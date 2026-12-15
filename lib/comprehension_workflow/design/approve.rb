# frozen_string_literal: true

require_relative 'decision'

module ComprehensionWorkflow
  module Design
    # Re-reads the current draft from disk, recomputes SHA-256, and locks it as Approved Design.
    class Approve
      include Decision

      ALLOWED_KEYS = %w[human_response].freeze

      # @param input [Hash] optional approval payload containing human_response
      # @return [Hash] persisted approval decision record
      def run(input = {})
        persist_decision { |version| build_record(version, input) }
      end

      private

      def build_record(version, input)
        payload = object(input || {})
        unknown = payload.keys - ALLOWED_KEYS
        assert(unknown.empty?, "unsupported approval fields: #{unknown.join(', ')}")
        response = payload.key?('human_response') ? text(payload, 'human_response') : 'Approved'
        {
          'design' => @store.design(version), 'decision' => 'approve',
          'human_response' => response, 'recorded_at' => Time.now.utc.iso8601
        }
      end
    end
  end
end
