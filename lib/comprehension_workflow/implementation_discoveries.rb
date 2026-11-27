# frozen_string_literal: true

require_relative 'implementation_escalation_query'
require_relative 'focus_exchange'

module ComprehensionWorkflow
  # Registers compatible discoveries and joins them to the attempt's Design Focus.
  class ImplementationDiscoveries
    include RecordFields

    TYPE = 'implementation_discovery'
    DIRECTORY = 'implementation-discoveries'
    LEVELS = %w[summary walkthrough].freeze

    # @param artifacts [Artifacts] slice containing the current attempt
    def initialize(artifacts)
      @artifacts = artifacts
      @store = artifacts.store
    end

    # @param input [Hash] escalation input containing exactly one candidate
    # @return [Hash] checked result with a discovery reference when registered
    def register(input)
      entries = items(object(input), 'candidates')
      assert(entries.one?, 'Register exactly one implementation discovery at a time')
      @store.synchronize { register_locked(input, object(entries.first)) }
    end

    # @param attempt [String] checked Implementation Attempt path
    # @param focus [Hash] checked Design Focus result
    # @return [Hash] Focus result with attempt-local targets and their digest
    def extend_focus(attempt, focus)
      return focus unless attempt

      registered = records(attempt, focus)
      return focus if registered.empty?

      targets = registered.map { |entry| target(entry) }
      focus.merge('effective_focus' => focus.fetch('effective_focus') + targets,
                  'discovery_sha256' => PolicySnapshot.digest(registered))
    end

    # @param attempt [String] checked Implementation Attempt path
    # @return [Boolean] whether registration has added a target for finalization
    def any?(attempt) = @store.numbered(directory(attempt)).any?

    private

    def directory(attempt) = "#{attempt.delete_suffix('.json')}/#{DIRECTORY}"

    def register_locked(input, candidate)
      context = ImplementationEscalationQuery.context(@artifacts, input)
      design = context.fetch(:design)
      attempt = context.fetch(:implementation)
      focus = FocusExchange.new(@artifacts).read(*design.values_at('version', 'sha256'))
      registered = records(attempt, focus)
      previous = registered.find { |entry| entry.dig('record', 'finding', 'id') == candidate['id'] }
      digest = PolicySnapshot.digest(candidate)
      return registration_result(design, attempt, previous) if previous&.dig('record', 'input_sha256') == digest

      result = ImplementationEscalationQuery.evaluate(@artifacts, context, [candidate])
      save_escalation(result, focus, digest, registered.size + 1, previous)
    end

    def save_escalation(result, focus, digest, number, previous)
      return result unless result['action'] == 'continue'

      finding = result.fetch('candidates').first
      assert(!previous, "Discovery #{finding['id']} already has a different registration in this attempt")
      return result unless finding['status'] == 'escalated'

      check_focus(focus)
      assert(canonical_id?(finding['id']), 'Use a canonical discovery ID such as IMPL-001')
      entry = publish(result.fetch('implementation'), focus, finding, digest, number)
      remember(entry)
      result.merge('discovery' => entry)
    end

    def records(attempt, focus)
      paths = @store.numbered(directory(attempt))
      return [] if paths.empty?

      check_focus(focus)
      entries = paths.map do |path|
        record = @store.record(path, object_class: UniqueJsonObject)
        check_record(record, attempt, focus)
        { 'path' => path, 'record' => record }
      end
      unique_ids(entries.map { |entry| entry.dig('record', 'finding') })
      entries
    end

    def check_focus(focus)
      assert(focus['effective_focus'].is_a?(Array) && focus.dig('active_basis', 'policy_sha256'),
             'Implementation discovery requires a resolved Focus Selection and frozen Policy')
    end

    def check_record(record, attempt, focus)
      policy_sha = focus.dig('active_basis', 'policy_sha256')
      assert(record['schema_version'].eql?(1) && record['implementation'] == attempt &&
             record['design'] == focus['design'] && record['policy_sha256'] == policy_sha,
             'Discovery does not match the Attempt, Design or Policy Snapshot')
      finding = object(record['finding'])
      assert(canonical_id?(finding['id']) && finding['relation'] == 'new_compatible' &&
             finding['status'] == 'escalated' && LEVELS.include?(finding['level']),
             'Discovery must be a compatible escalated Focus Target')
      %w[fact comparison].each { |key| text(finding, key) }
      items(record, 'related')
    end

    def canonical_id?(id)
      id.is_a?(String) && ImplementationEscalation::ID.match?(id) &&
        id == format('IMPL-%03d', id.delete_prefix('IMPL-').to_i)
    end

    def publish(attempt, focus, finding, digest, number)
      record = {
        'schema_version' => 1, 'implementation' => attempt, 'design' => focus.fetch('design'),
        'policy_sha256' => focus.dig('active_basis', 'policy_sha256'), 'input_sha256' => digest,
        'finding' => finding, 'related' => related(focus, finding), 'recorded_at' => Time.now.utc.iso8601
      }
      path = "#{directory(attempt)}/#{number}.json"
      @store.save(path, "#{JSON.pretty_generate(record)}\n")
      { 'path' => path, 'record' => record }
    end

    def related(focus, finding)
      blocks = finding.fetch('block_ids', [])
      return [] if blocks.empty?

      index = @artifacts.design_index(*focus.fetch('design').values_at('version', 'sha256'))
      rationales = index.fetch('blocks').flat_map do |block|
        blocks.include?(block['id']) ? block.fetch('rationale_ids', []) : []
      end
      blocks + rationales.uniq
    end

    def registration_result(design, attempt, entry)
      remember(entry)
      { 'design' => design, 'implementation' => attempt, 'action' => 'continue',
        'candidates' => [entry.dig('record', 'finding')], 'discovery' => entry }
    end

    def remember(entry)
      RecoveryChecks.new(@store, RecordChecks.new(@store)).remember(entry.fetch('path'))
    end

    def target(entry)
      record = entry.fetch('record')
      finding = record.fetch('finding')
      { 'target_type' => TYPE, 'target_id' => finding.fetch('id'), 'level' => finding.fetch('level'),
        'title' => finding.fetch('fact'), 'comparison' => finding.fetch('comparison'),
        'related' => record.fetch('related'), 'discovery' => entry.fetch('path') }
    end
  end
end
