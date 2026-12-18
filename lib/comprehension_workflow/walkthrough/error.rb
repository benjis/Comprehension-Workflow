# frozen_string_literal: true

module ComprehensionWorkflow
  module Walkthrough
    # Domain error carrying a machine-readable code serialized as stdout JSON on exit 1.
    class Error < StandardError
      attr_reader :code, :details

      # @param code [String] machine-readable error identifier
      # @param message [String] human-readable explanation
      # @param details [Hash] optional extra fields merged into JSON error output
      def initialize(code, message, details: {})
        @code = code
        @details = details
        super(message)
      end

      # @return [Hash] JSON-serializable error payload
      def to_h
        details.merge(
          'error' => code,
          'message' => message
        )
      end
    end
  end
end
