# frozen_string_literal: true

module ComprehensionWorkflow
  module Design
    # Parses, orders, and increments Design Draft versions.
    module Version
      INTEGER = /\Av[1-9]\d*\z/
      LEGACY = /\Av[1-9]\d*\.(?:0|[1-9]\d*)\z/
      ANY = /\Av[1-9]\d*(?:\.(?:0|[1-9]\d*))?\z/

      # @param value [Object] candidate version string
      # @return [Boolean] whether value is a supported integer or legacy version
      def self.valid?(value)
        value.is_a?(String) && ANY.match?(value)
      end

      # @param version [String] valid version string
      # @return [Array<Integer>] numeric sort key
      def self.sort_key(version)
        raise ArtifactError, 'Invalid design version' unless valid?(version)

        parts = version.delete_prefix('v').split('.').map(&:to_i)
        parts.length == 1 ? [parts[0], -1] : parts
      end

      # @param prior [String, nil] latest existing version, or nil for initial draft
      # @return [String] next integer version (e.g. 'v1', 'v2')
      def self.next_version(prior)
        return 'v1' unless prior

        major = sort_key(prior).first
        "v#{major + 1}"
      end
    end
  end
end
