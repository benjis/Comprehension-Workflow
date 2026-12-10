# frozen_string_literal: true

require_relative '../../artifact_store'
require_relative 'design_block_index'

module ComprehensionWorkflow
  # Checks the requested design identity and derives the index without changing slice state.
  class DesignIndexQuery
    # @param store [ArtifactStore] the slice's artifact store
    # @param recovery [RecoveryChecks] checker for the existing slice history
    # @param version [String] the saved design version to query
    # @param expected_sha256 [String] the hash of the draft being queried
    # @return [Hash] design identity and source locations in the checked draft
    def self.read(store, recovery, version, expected_sha256)
      design, markdown = checked_draft(store, recovery, version, expected_sha256)
      DesignBlockIndex.build(design, markdown)
    end

    # @param store [ArtifactStore] the slice's artifact store
    # @param recovery [RecoveryChecks] checker for the existing slice history
    # @param version [String] the saved design version to query
    # @param expected_sha256 [String] the hash of the draft being queried
    # @return [Array<Hash, String>] design identity and the exact checked Markdown
    def self.checked_draft(store, recovery, version, expected_sha256)
      unless version.is_a?(String) && ArtifactStore::VERSION.match?(version)
        raise ArtifactError, 'Invalid design version'
      end

      unless expected_sha256.is_a?(String) && ArtifactStore::DIGEST.match?(expected_sha256)
        raise ArtifactError, 'Expected a SHA-256 with 64 lowercase hexadecimal characters'
      end

      recovery.validate!
      design, markdown = store.read_design(version)
      unless design.fetch('sha256') == expected_sha256
        raise ArtifactError, "#{design.fetch('path')}: SHA-256 does not match this version"
      end

      [design, markdown]
    end

    private_class_method :checked_draft
  end
end
