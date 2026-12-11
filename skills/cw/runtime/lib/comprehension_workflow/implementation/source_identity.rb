# frozen_string_literal: true

require 'open3'

module ComprehensionWorkflow
  module Implementation
    # Verifies git_commit source references and detects workspace drift in scope.
    class SourceIdentity
      # Ignore only untracked workflow records when a Git scope covers the whole project.
      ARTIFACT_PREFIX = '.comprehension-workflow/'
      GIT_ENV = %w[GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE GIT_OBJECT_DIRECTORY
                   GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_QUARANTINE_PATH GIT_PREFIX]
                .to_h { |key| [key, nil] }.merge('GIT_NO_REPLACE_OBJECTS' => '1').freeze

      # @param store [ArtifactStore] paths for the target project and slice
      def initialize(store)
        @store = store
      end

      # @param source [Hash] candidate source identity from an implementation record
      # @return [Boolean] whether the current project still matches that identity
      def current?(source)
        validate!(source)
        git_current?(source)
      end

      # @param source [Hash] git commit source record
      # @return [void]
      def validate!(source)
        assert(source.is_a?(Hash), 'expected an object')
        scope = source['scope']
        assert(scope.is_a?(Array) && !scope.empty?, 'scope must contain project-relative paths')
        scope.each { |entry| @store.project_path(entry) }
        assert(source['kind'] == 'git_commit', 'only git_commit source identity is supported')
        validate_commit(source['commit'])
      end

      # @param source [Hash] checked candidate source identity
      # @param relative [String] project-relative source location
      # @return [Boolean] whether the file is included in the candidate commit
      def includes_file?(source, relative)
        return false unless covers_path?(source.fetch('scope'), relative)

        type, status = git('cat-file', '-t', "#{source.fetch('commit')}:./#{relative}")
        status.success? && type.strip == 'blob'
      end

      # @param scope [Array<String>] project-relative files and directories
      # @param relative [String] project-relative path to check
      # @return [Boolean] whether the path falls in the declared scope
      def covers_path?(scope, relative)
        path = @store.project_path(relative)
        scope.any? do |entry|
          base = @store.project_path(entry)
          base == path || path.start_with?("#{base}/")
        end
      end

      private

      def validate_commit(commit)
        assert(commit.is_a?(String) && /\A(?:[0-9a-f]{40}|[0-9a-f]{64})\z/.match?(commit),
               'commit must be a full object ID')
        resolved, status = git('rev-parse', '--verify', "#{commit}^{commit}")
        assert(status.success? && resolved.chomp == commit,
               'commit does not resolve as a full commit ID in the target project')
      end

      def git_current?(source)
        head, status = git('rev-parse', '--verify', 'HEAD')
        return false unless status.success? && head.chomp == source.fetch('commit')

        scope = source.fetch('scope')
        flags, listed = git('ls-files', '-v', '-z', '--', *scope)
        assert(listed.success? && flags.split("\0").none? { |entry| /\A(?:S|[a-z]) /.match?(entry) },
               'Git index flags prevent checking the working source in scope')
        commit = source.fetch('commit')
        _, diff = git('diff', '--quiet', '--ignore-submodules=none', commit, '--', *scope)
        _, staged = git('diff', '--cached', '--quiet', '--ignore-submodules=none', commit, '--', *scope)
        untracked, status = git('ls-files', '--others', '--exclude-standard', '-z', '--', *scope)
        diff.success? && staged.success? && status.success? &&
          untracked.split("\0").all? { |path| path.start_with?(ARTIFACT_PREFIX) }
      end

      def git(*)
        Open3.capture2e(GIT_ENV, 'git', '--literal-pathspecs', '-C', @store.project, *)
      end

      def assert(condition, message)
        raise ArtifactError, "source: #{message}" unless condition
      end
    end
  end
end
