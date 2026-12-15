# frozen_string_literal: true

require 'digest'
require_relative '../record_fields'
require_relative 'diff'
require_relative 'version'

module ComprehensionWorkflow
  module Design
    # Saves a new integer-versioned Design Draft (v1.md, v2.md, ...) and computes its SHA-256.
    class Draft
      include RecordFields

      # @param store [ArtifactStore] slice file store
      # @param workflow [WorkflowStatus] workflow state machine
      # @param recovery [RecoveryChecks] integrity validator
      def initialize(store, workflow, recovery)
        @store = store
        @workflow = workflow
        @recovery = recovery
      end

      # @param bytes [String] UTF-8 Markdown content
      # @return [Hash] design identity, absolute_path, and unified diff for v2+
      def run(bytes)
        @store.synchronize do
          @recovery.validate!
          version = target_version(bytes)
          path = @store.checked_draft_path(version, bytes)
          @store.save(path, bytes) unless @store.exist?(path)
          result = @store.design(version).merge('absolute_path' => @store.path(path))
          result['diff'] = Diff.new(@store, @recovery).run if version != 'v1' && @store.versions.size >= 2
          result
        end
      end

      private

      def target_version(bytes)
        current = @workflow.status
        assert(!%w[complete blocked].include?(current['phase']), 'cannot draft a new version in this phase')
        assert(current['action'] != 'initialize', 'save slice.json before creating a draft')

        prior = current['version']
        return Version.next_version(nil) unless prior
        return idempotent_version(prior, bytes) if current['action'] == 'decide'

        assert(current['action'] == 'revise', 'a new draft requires a pending design, feedback, or recorded defect')
        assert(Digest::SHA256.hexdigest(bytes) != @store.design(prior).fetch('sha256'),
               'revise the Design Draft to address the saved feedback')
        Version.next_version(prior)
      end

      def idempotent_version(prior, bytes)
        expected = @store.design(prior).fetch('sha256')
        assert(Digest::SHA256.hexdigest(bytes) == expected, 'record feedback before drafting a new version')
        prior
      end
    end
  end
end
