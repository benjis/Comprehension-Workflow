# frozen_string_literal: true

require 'open3'
require 'shellwords'
require_relative '../record_fields'

module ComprehensionWorkflow
  module Design
    # Produces an exact unified diff between two saved Design Draft versions.
    class Diff
      include RecordFields

      # @param store [ArtifactStore] slice file store
      # @param recovery [RecoveryChecks] integrity validator
      def initialize(store, recovery)
        @store = store
        @recovery = recovery
      end

      # @param from_version [String, nil] baseline version (defaults to second-latest)
      # @param to_version [String, nil] target version (defaults to latest)
      # @return [Hash] from, to, changed, diff, and editor_command
      def run(from_version = nil, to_version = nil)
        @recovery.validate!
        from_ver, to_ver = resolve_versions(from_version, to_version)
        from_id = @store.design(from_ver)
        to_id = @store.design(to_ver)
        from_abs = @store.path(from_id.fetch('path'))
        to_abs = @store.path(to_id.fetch('path'))
        diff_text, changed = unified_diff(from_id.fetch('path'), to_id.fetch('path'), from_abs, to_abs)
        editor_cmd = "code --diff #{Shellwords.escape(from_abs)} #{Shellwords.escape(to_abs)}"
        {
          'slice_id' => @store.slice_id, 'from' => from_id, 'to' => to_id,
          'changed' => changed, 'diff' => diff_text, 'editor_command' => editor_cmd
        }
      end

      private

      def resolve_versions(from_version, to_version)
        if from_version.nil? && to_version.nil?
          versions = @store.versions
          assert(versions.size >= 2, 'at least two design versions are required to diff')
          return versions.last(2)
        end
        assert(from_version && to_version, 'supply both FROM and TO versions, or omit both')
        [from_version, to_version]
      end

      def unified_diff(from_label, to_label, from_abs, to_abs)
        out, err, status = Open3.capture3('diff', '-u', '--label', from_label, '--label', to_label, from_abs, to_abs)
        assert([0, 1].include?(status.exitstatus), "diff failed: #{err.strip}")
        [out, status.exitstatus == 1]
      end
    end
  end
end
