# frozen_string_literal: true

require_relative 'decision'

module ComprehensionWorkflow
  module Design
    # Records human feedback for the pending Design Draft so the slice enters revision.
    class Feedback
      include Decision

      ALLOWED_KEYS = %w[feedback human_response].freeze

      # @param input [Hash] feedback payload containing feedback and optional human_response
      # @return [Hash] persisted decision record
      def run(input)
        persist_decision { |version| build_record(version, input) }
      end

      private

      def build_record(version, input)
        payload = object(input)
        unknown = payload.keys - ALLOWED_KEYS
        assert(unknown.empty?, "unsupported design feedback fields: #{unknown.join(', ')}")
        comment = text(payload, 'feedback')
        response = payload.key?('human_response') ? text(payload, 'human_response') : comment
        {
          'design' => @store.design(version), 'decision' => 'feedback',
          'human_response' => response, 'overall_feedback' => comment,
          'recorded_at' => Time.now.utc.iso8601
        }
      end
    end
  end
end
