# frozen_string_literal: true

require 'open3'
require 'find'

module ComprehensionWorkflow
  # Verifies commit and manifest references, and detects changes to the candidate.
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
      return git_current?(source) if source['kind'] == 'git_commit'

      expected = source.fetch('files').map { |entry| @store.project_path(entry.fetch('path')) }
      return false unless scoped_files(source) == expected.sort

      source.fetch('files').all? do |entry|
        filename = @store.project_path(entry.fetch('path'))
        File.file?(filename) && Digest::SHA256.file(filename).hexdigest == entry['sha256']
      end
    end

    # @param source [Hash] git commit or file manifest record
    # @return [void]
    def validate!(source)
      assert(source.is_a?(Hash), 'expected an object')
      scope = source['scope']
      assert(scope.is_a?(Array) && !scope.empty?, 'scope must contain project-relative paths')
      scope.each { |entry| @store.project_path(entry) }

      case source['kind']
      when 'git_commit' then validate_commit(source['commit'])
      when 'file_manifest' then validate_manifest(source)
      else raise ArtifactError, 'source: unknown source kind'
      end
    end

    # @param source [Hash] checked candidate source identity
    # @param relative [String] project-relative source location
    # @return [Boolean] whether the file is included in the candidate
    def includes_file?(source, relative)
      path = @store.project_path(relative)
      if source['kind'] == 'file_manifest'
        return source.fetch('files').any? { |entry| @store.project_path(entry.fetch('path')) == path }
      end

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

    def validate_manifest(source)
      files = source['files']
      assert(files.is_a?(Array) && !files.empty?, 'manifest must list at least one file')
      paths = files.map { |entry| validate_manifest_entry(entry, source.fetch('scope')) }
      assert(paths.uniq == paths, 'manifest paths must be unique')
      validate_snapshot(source['snapshot'])
    end

    def validate_manifest_entry(entry, scope)
      assert(entry.is_a?(Hash) && entry['path'].is_a?(String) && digest?(entry['sha256']),
             'manifest entries require a path and SHA-256')
      assert(covers_path?(scope, entry['path']), "manifest file is outside of scope: #{entry['path']}")
      entry['path']
    end

    def validate_snapshot(snapshot)
      assert(snapshot.is_a?(Hash) && snapshot['path'].is_a?(String) && digest?(snapshot['sha256']),
             'snapshot requires a path and SHA-256')
      instructions = snapshot['restore']
      assert(instructions.is_a?(String) && !instructions.strip.empty?, 'snapshot requires restore instructions')
      filename = @store.project_path(snapshot['path'])
      assert(!filename.start_with?("#{@store.root}/"), 'snapshot must be outside the slice directory')
      assert(File.file?(filename) && Digest::SHA256.file(filename).hexdigest == snapshot['sha256'],
             'snapshot is missing or its SHA-256 changed')
    end

    def scoped_files(source)
      excluded = [File.join(@store.project, '.git'), File.join(@store.project, '.comprehension-workflow'),
                  @store.project_path(source.dig('snapshot', 'path'))]
      files = source.fetch('scope').flat_map do |relative|
        base = @store.project_path(relative)
        next [] unless File.exist?(base)

        Find.find(base).filter_map do |filename|
          Find.prune if excluded.include?(filename)
          assert(!File.symlink?(filename), "symlink in source scope: #{filename}")
          filename if File.file?(filename)
        end
      end
      files.uniq.sort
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

    def digest?(value)
      value.is_a?(String) && ArtifactStore::DIGEST.match?(value)
    end

    def assert(condition, message)
      raise ArtifactError, "source: #{message}" unless condition
    end
  end
end
