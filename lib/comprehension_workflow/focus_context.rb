# frozen_string_literal: true

require 'json'
require_relative 'design_recommendation_query'
require_relative 'policy_snapshot'
require_relative 'stale_focus_basis'

module ComprehensionWorkflow
  # Projects a checked design and its recommendations into typed, read-only Focus Targets.
  class FocusContext
    include RecordFields
    extend RecordFields

    SCHEMA_VERSION = 1
    TARGET_FIELDS = %w[target_type target_id].freeze
    SELECTION_FIELDS = %w[design policy_sha256 basis_sha256 overrides].freeze

    # @param artifacts [Artifacts] access to the requested design and its frozen Policy
    # @param input [Hash] B3 assessments for that design
    # @return [FocusContext] checked recommendation basis
    # @raise [ArtifactError] if B3 validation fails or the review has no Policy Snapshot
    def self.read(artifacts, input)
      index, recommendations, review_policy = DesignRecommendationQuery.read_with_index(artifacts, input)
      assert(review_policy.fetch('policy_source') == 'snapshot', 'Focus context requires a frozen Policy Snapshot')
      new(index, recommendations, review_policy)
    end

    # @param index [Hash] index of the checked design
    # @param policy_review [Hash] frozen Policy and its checked identity
    # @param input [Hash] original B3 assessments
    # @return [FocusContext] recommendation basis reconstructed without reading workflow state
    def self.from_snapshot(index, policy_review, input)
      assert(policy_review.fetch('policy_source') == 'snapshot', 'Focus context requires a frozen Policy Snapshot')
      recommendations = DesignRecommendationQuery.evaluate(index, policy_review, input)
      new(index, recommendations, policy_review)
    end

    def initialize(index, recommendations, review_policy)
      policy = review_policy.fetch('policy')
      blocks = recommendations.fetch('blocks')
      basis = {
        'schema_version' => SCHEMA_VERSION,
        'design' => index.fetch('design'),
        'policy_sha256' => review_policy.fetch('policy_sha256'),
        'targets' => block_targets(blocks) + rationale_targets(index, blocks, policy.fetch('levels'))
      }
      # Keep a private copy so changes to input or returned hashes cannot alter the basis.
      @context_json = JSON.generate(basis.merge('basis_sha256' => PolicySnapshot.digest(basis))).freeze
    end

    private_class_method :new

    # @return [Hash] a copy of the canonical basis fields and their identity
    def to_h = JSON.parse(@context_json)

    # @param selection [Hash, nil] exact Design, Policy, basis digest, and typed override list
    # @return [Hash] canonical overrides and effective Focus for all targets
    # @raise [StaleFocusBasis] when the design and Policy match a different valid basis digest
    # @raise [ArtifactError] for an invalid selection or mismatched Design or Policy identity
    def resolve(selection = nil)
      context = to_h
      targets = context.fetch('targets')
      overrides = selection.nil? ? {} : checked_overrides(context, targets, selection)
      effective = targets.map { |target| effective_focus(target, overrides) }
      normalized = effective.select { |item| item['source'] == 'human_override' }
                            .map { |item| item.except('source') }
      { 'overrides' => normalized, 'effective_focus' => effective }
    end

    private

    def block_targets(blocks)
      blocks.map do |block|
        target = identity('logical_block', block.fetch('block_id'))
        recommendation = if block['level']
                           { 'level' => block.fetch('level'), 'source' => 'b3',
                             'assessments' => block.fetch('assessments') }
                         end
        target.merge('recommendation' => recommendation, 'needs_context' => block.fetch('needs_context', []))
              .merge(recommendation ? {} : { 'unavailable_reason' => 'needs_context' })
      end
    end

    def rationale_targets(index, blocks, levels)
      by_id = blocks.to_h { |block| [block.fetch('block_id'), block] }
      linked = Hash.new { |map, id| map[id] = [] }
      index.fetch('blocks').each do |block|
        block.fetch('rationale_ids').uniq.each do |id|
          linked[id] << by_id.fetch(block.fetch('id'))
        end
      end
      index.fetch('rationales').map do |rationale|
        id = rationale.fetch('id')
        rationale_target(id, linked.fetch(id, []), levels)
      end
    end

    def rationale_target(id, linked, levels)
      known, unresolved = linked.partition { |entry| entry['level'] }
      target = identity('design_rationale', id).merge(
        'linked_block_levels' => linked.map { |entry| entry.slice('block_id', 'level') },
        'unresolved_block_ids' => unresolved.map { |entry| entry.fetch('block_id') },
        'needs_context' => linked_questions(linked),
        'recommendation' => rationale_recommendation(known, unresolved, levels)
      )
      return target unless known.empty?

      target.merge('unavailable_reason' => linked.empty? ? 'unlinked' : 'no_usable_block_recommendations')
    end

    def linked_questions(linked)
      linked.flat_map do |entry|
        entry.fetch('needs_context', []).map { |question| question.merge('block_id' => entry.fetch('block_id')) }
      end
    end

    def rationale_recommendation(known, unresolved, levels)
      return if known.empty?

      level = known.map { |entry| entry.fetch('level') }.max_by { |value| levels.index(value) }
      { 'level' => level, 'source' => 'linked_blocks', 'coverage' => unresolved.empty? ? 'complete' : 'partial' }
    end

    def checked_overrides(context, targets, selection)
      check_selection_identity(context, selection)
      overrides = index_overrides(targets, items(selection, 'overrides'))
      check_basis(context, selection)
      overrides
    end

    def index_overrides(targets, entries)
      known_targets = targets.to_h { |target| [target.values_at(*TARGET_FIELDS), target] }
      entries.each_with_object({}) do |entry, overrides|
        check_fields(entry, TARGET_FIELDS + ['level'], 'Focus override')
        key = entry.values_at(*TARGET_FIELDS)
        assert(known_targets.key?(key), "Unknown Focus Target #{key.inspect}")
        assert(!overrides.key?(key), "Duplicate Focus Target #{key.inspect}")
        overrides[key] = enum(entry, 'level', Policy::LEVELS)
      end
    end

    def check_selection_identity(context, selection)
      check_fields(selection, SELECTION_FIELDS, 'Focus selection')
      assert(selection['design'] == context.fetch('design'), 'Focus selection Design Identity does not match')
      assert(selection['policy_sha256'] == context.fetch('policy_sha256'),
             'Focus selection Policy Snapshot does not match')
    end

    def check_basis(context, selection)
      selected = text(selection, 'basis_sha256')
      assert(/\A[0-9a-f]{64}\z/.match?(selected), 'basis_sha256: expected a lowercase SHA-256 digest')
      current = context.fetch('basis_sha256')
      raise StaleFocusBasis.new(selected, current) unless selected == current
    end

    def check_fields(record, fields, label)
      object(record)
      assert(record.keys.size == fields.size && (fields - record.keys).empty?,
             "#{label}: expected #{fields.join(', ')}")
    end

    def effective_focus(target, overrides)
      fields = target.slice(*TARGET_FIELDS)
      recommendation = target.dig('recommendation', 'level')
      override = overrides[fields.values_at(*TARGET_FIELDS)]
      return fields.merge('level' => override, 'source' => 'human_override') if override && override != recommendation

      fields.merge('level' => recommendation, 'source' => recommendation ? 'recommendation' : 'unselected')
    end

    def identity(type, id)
      { 'target_type' => type, 'target_id' => id }
    end
  end
end
