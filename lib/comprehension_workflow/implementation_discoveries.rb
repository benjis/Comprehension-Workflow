# frozen_string_literal: true

require_relative 'implementation_escalation_query'
require_relative 'unique_json_object'

module ComprehensionWorkflow
  # Records compatible implementation findings against the Approved Design.
  class ImplementationDiscoveries
    include RecordFields

    DIRECTORY = 'implementation-discoveries'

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

    private

    def directory(attempt) = "#{attempt.delete_suffix('.json')}/#{DIRECTORY}"

    def register_locked(input, candidate)
      context = ImplementationEscalationQuery.context(@artifacts, input)
      design = context.fetch(:design)
      attempt = context.fetch(:implementation)
      registered = records(attempt, design)
      previous = registered.find { |entry| entry.dig('record', 'finding', 'id') == candidate['id'] }
      if previous
        assert(previous.dig('record', 'finding').except('status') == candidate,
               "Discovery #{candidate['id']} already has a different registration in this attempt")
        return registration_result(design, attempt, previous)
      end

      result = ImplementationEscalation.build(context, [candidate])
      finding = result.fetch('candidates').first
      return result unless finding['status'] == 'compatible'

      assert(canonical_id?(finding['id']), 'Use a canonical discovery ID such as IMPL-001')
      entry = publish(attempt, design, finding, registered.size + 1)
      remember(entry)
      result.merge('discovery' => entry)
    end

    def records(attempt, design)
      entries = @store.numbered(directory(attempt)).map do |path|
        record = @store.record(path, object_class: UniqueJsonObject)
        check_record(record, attempt, design)
        { 'path' => path, 'record' => record }
      end
      unique_ids(entries.map { |entry| entry.dig('record', 'finding') })
      entries
    end

    def check_record(record, attempt, design)
      assert(record['schema_version'].eql?(1) && record['implementation'] == attempt && record['design'] == design,
             'Discovery does not match the Attempt or Approved Design')
      finding = object(record['finding'])
      assert(canonical_id?(finding['id']) && finding.values_at('relation', 'status') == %w[new_compatible compatible],
             'Discovery must be a compatible implementation finding')
      %w[fact comparison].each { |key| text(finding, key) }
      items(record, 'related')
    end

    def canonical_id?(id)
      id.is_a?(String) && ImplementationEscalation::ID.match?(id) &&
        id == format('IMPL-%03d', id.delete_prefix('IMPL-').to_i)
    end

    def publish(attempt, design, finding, number)
      record = {
        'schema_version' => 1, 'implementation' => attempt, 'design' => design,
        'finding' => finding, 'related' => related(design, finding), 'recorded_at' => Time.now.utc.iso8601
      }
      path = "#{directory(attempt)}/#{number}.json"
      @store.save(path, "#{JSON.pretty_generate(record)}\n")
      { 'path' => path, 'record' => record }
    end

    def related(design, finding)
      blocks = finding.fetch('block_ids', [])
      return [] if blocks.empty?

      index = @artifacts.design_index(*design.values_at('version', 'sha256'))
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
  end
end
