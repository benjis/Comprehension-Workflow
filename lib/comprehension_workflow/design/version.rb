# frozen_string_literal: true

module ComprehensionWorkflow
  module Design
    # Parses, orders, and increments integer Design Draft versions (v1, v2, ...).
    module Version
      INTEGER = /\Av[1-9]\d*\z/

      # @param value [Object] candidate version string
      # @return [Boolean] whether value is a supported integer version
      def self.valid?(value)
        value.is_a?(String) && INTEGER.match?(value)
      end

      # @param version [String] valid version string
      # @return [Integer] numeric sort key
      def self.sort_key(version)
        raise ArtifactError, 'Invalid design version' unless valid?(version)

        version.delete_prefix('v').to_i
      end

      # @param prior [String, nil] latest existing version, or nil for initial draft
      # @return [String] next integer version (e.g. 'v1', 'v2')
      def self.next_version(prior)
        return 'v1' unless prior

        "v#{sort_key(prior) + 1}"
      end
    end
  end
end
