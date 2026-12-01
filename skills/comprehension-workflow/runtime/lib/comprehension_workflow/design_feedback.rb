# frozen_string_literal: true

require_relative 'design_block_index'
require_relative 'record_fields'

module ComprehensionWorkflow
  # Checks feedback against the exact historical draft referenced by the decision.
  class DesignFeedback
    include RecordFields

    CATEGORIES = {
      'simplify' => 'Simplify / Remove',
      'split' => 'Split / Decompose',
      'clarify' => 'Clarify / Explain',
      'change' => 'Change / Alternative',
      'correct' => 'Correct / Missing Behavior',
      'other' => 'Other'
    }.freeze
    FIELDS = %w[target_type target_id category comment].freeze

    # @param store [ArtifactStore] reviewed slice
    # @param design [Hash] verified Design Identity
    def initialize(store, design)
      @store = store
      @design = design
    end

    # @param record [Hash] saved or proposed decision
    # @return [void]
    def validate(record)
      case enum(record, 'decision', %w[approve feedback reject])
      when 'approve'
        assert(!record.key?('annotations') && !record.key?('overall_feedback'),
               'Submit or discard annotations before approval')
      when 'feedback'
        feedback_text(record, 'overall_feedback') if record.key?('overall_feedback')
        annotations = validate_annotations(record)
        assert(record.key?('overall_feedback') || !annotations.empty?, 'Enter an annotation or overall feedback')
      when 'reject'
        feedback_text(record, 'reason')
        assert(!record.key?('overall_feedback'), 'Use the reason field for rejection feedback')
        validate_annotations(record)
      end
    end

    private

    def feedback_text(record, field)
      assert(text(record, field).match?(/[^[:space:]]/), "#{field}: expected nonempty text")
    end

    def validate_annotations(record)
      entries = record.key?('annotations') ? items(record, 'annotations') : []
      return entries if entries.empty?

      design, markdown = @store.read_design(@design.fetch('version'))
      assert(design == @design, 'Annotation target draft no longer matches the reviewed Design Identity')
      known = DesignBlockIndex.build(design, markdown).fetch('annotation_targets').to_h do |target|
        target.values_at('id', 'target_type')
      end
      ids = unique_ids(entries, 'target_id')
      entries.zip(ids).each do |entry, id|
        assert(entry.size == FIELDS.size && (FIELDS - entry.keys).empty?, "Invalid annotation fields for #{id}")
        assert(known.key?(id) && known[id] == entry['target_type'],
               "Unknown annotation target #{id} or incorrect target type")
        enum(entry, 'category', CATEGORIES.keys)
        feedback_text(entry, 'comment')
      end
      entries
    end
  end
end
