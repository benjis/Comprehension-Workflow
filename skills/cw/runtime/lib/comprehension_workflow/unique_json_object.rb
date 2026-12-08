# frozen_string_literal: true

require_relative 'artifact_error'

module ComprehensionWorkflow
  # JSON.parse inserts fields through this hash so duplicate keys cannot replace evidence.
  class UniqueJsonObject < Hash
    def []=(key, value)
      raise ArtifactError, "Duplicate JSON key #{key.inspect}" if key?(key)

      super
    end
  end
end
