# frozen_string_literal: true

module ComprehensionWorkflow
  module Walkthrough
    # Domain error carrying a machine-readable code serialized as stdout JSON on exit 1.
    class Error < StandardError
      attr_reader :code

      # @param code [String] machine-readable error identifier
      # @param message [String] human-readable explanation
      def initialize(code, message)
        @code = code
        super(message)
      end

      # @return [Hash{String => String}] JSON-serializable error payload
      def to_h
        {
          'error' => code,
          'message' => message
        }
      end
    end
  end
end
