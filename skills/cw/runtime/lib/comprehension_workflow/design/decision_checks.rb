# frozen_string_literal: true

require_relative '../record_fields'

module ComprehensionWorkflow
  module Design
    # Validates persisted or candidate decision.json records.
    class DecisionChecks
      include RecordFields

      # @param store [ArtifactStore] slice file store
      def initialize(store)
        @store = store
      end

      # @param record [Hash] decision record
      # @param base [String] version directory path
      # @return [void]
      def validate(record, base)
        check_supersedes(record, base) if record.key?('supersedes')
        text(record, 'human_response')
        timestamp(record, 'recorded_at')
        case enum(record, 'decision', %w[approve feedback])
        when 'approve'
          assert(!record.key?('overall_feedback'), 'overall_feedback is not allowed on approval')
        when 'feedback'
          text(record, 'overall_feedback')
        end
      end

      private

      def check_supersedes(record, base)
        relative = text(record, 'supersedes')
        earlier = @store.versions.take_while { |version| "versions/#{version}" != base }
        names = ->(version) { %W[#{version}.md decision.json design-defect.json] }
        valid = earlier.any? { |version| names.call(version).any? { |name| relative == "versions/#{version}/#{name}" } }
        assert(valid, 'supersedes must point to an earlier design record')
        @store.read(relative)
      end
    end
  end
end
