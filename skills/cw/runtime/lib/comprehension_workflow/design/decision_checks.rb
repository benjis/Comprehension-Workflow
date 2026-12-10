# frozen_string_literal: true

require_relative '../record_fields'

module ComprehensionWorkflow
  module Design
    # Validates persisted or candidate decision.json records, including legacy review/reject formats.
    class DecisionChecks
      include RecordFields

      # @param store [ArtifactStore] slice file store
      # @param checks [RecordChecks] record validator for review links
      def initialize(store, checks)
        @store = store
        @checks = checks
      end

      # @param record [Hash] decision record
      # @param base [String] version directory path
      # @param live [Boolean] whether this is a live write (disallows legacy reject)
      # @return [void]
      def validate(record, base, live: false)
        check_review_link(record, base) if record.key?('review')
        check_supersedes(record, base) if record.key?('supersedes')
        text(record, 'human_response')
        timestamp(record, 'recorded_at')
        validate_choice(record, live)
      end

      # @param record [Hash] review or decision record with supersedes
      # @param base [String] version directory path
      # @return [void]
      def check_supersedes(record, base)
        relative = text(record, 'supersedes')
        earlier = @store.versions.take_while { |version| "versions/#{version}" != base }
        names = ->(version) { %W[#{version}.md draft.md review.json decision.json design-defect.json] }
        valid = earlier.any? { |version| names.call(version).any? { |name| relative == "versions/#{version}/#{name}" } }
        assert(valid, 'supersedes must point to an earlier design record')
        @store.read(relative)
      end

      private

      def check_review_link(record, base)
        assert(record['review'] == "#{base}/review.json", 'decision must reference the review for this version')
        @checks.check(record['review'])
      end

      def validate_choice(record, live)
        allowed = live ? %w[approve feedback] : %w[approve feedback reject]
        case enum(record, 'decision', allowed)
        when 'approve'
          assert(!record.key?('annotations') && !record.key?('overall_feedback'),
                 'Submit or discard annotations before approval')
        when 'feedback'
          validate_feedback(record)
        when 'reject'
          text(record, 'reason')
          assert(!record.key?('overall_feedback'), 'Use the reason field for rejection feedback')
        end
      end

      def validate_feedback(record)
        text(record, 'overall_feedback') if record.key?('overall_feedback')
        annotations = record.key?('annotations') ? items(record, 'annotations') : []
        assert(record.key?('overall_feedback') || !annotations.empty?, 'Enter an annotation or overall feedback')
      end
    end
  end
end
