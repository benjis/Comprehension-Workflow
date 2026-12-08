# frozen_string_literal: true

require 'open3'
require_relative 'source_identity'

module ComprehensionWorkflow
  # Git operations for the checkout dedicated to a slice.
  class SliceGit
    OPERATION_PATHS = %w[MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD rebase-merge rebase-apply sequencer
                         BISECT_START].freeze

    attr_reader :project, :branch

    # @param project [String] target project directory
    # @return [Hash<String, String, nil>] registered worktree paths and branch refs
    def self.worktrees(project)
      root, _, root_status = git(project, 'rev-parse', '--show-toplevel')
      return {} unless root_status.success? && File.realpath(root.chomp) == project

      output, error, status = git(project, 'worktree', 'list', '--porcelain', '-z')
      raise ArtifactError, "Git worktree list failed: #{error.strip}" unless status.success?

      output.force_encoding(Encoding.find('filesystem')).split("\0\0").to_h do |record|
        path, *fields = record.split("\0")
        branch = fields.find { |field| field.start_with?('branch ') }
        [path.delete_prefix('worktree '), branch&.delete_prefix('branch ')]
      end
    rescue Errno::ENOENT
      {}
    end

    def self.git(project, *)
      Open3.capture3(SourceIdentity::GIT_ENV, 'git', '--literal-pathspecs', '-C', project, *, binmode: true)
    end

    # @param store [ArtifactStore] project root and slice identifier
    def initialize(store)
      @store = store
      @project = store.project
      @branch = "feat/implementation/#{store.slice_id}"
    end

    # @param destination [String] path for a new, dedicated worktree
    # @param base [String, nil] developer-selected integration branch
    # @return [Hash] checkout to use, or a reason to use the snapshot workflow
    def prepare(destination, base = nil)
      return fallback('The target is not the root of a usable Git worktree.') unless usable?
      return checkout(project) if on_slice_branch?
      return fallback('This slice already has records here. Resume in this checkout with a snapshot.') if
        @store.exist?('slice.json')

      occupied = branch_worktree
      return fallback('The slice branch is already checked out. Confirm ownership before resuming there.', occupied) if
        occupied

      create_worktree(destination, base)
    rescue Errno::ENOENT
      fallback('Git or the requested worktree parent directory is unavailable.')
    end

    # @return [Boolean] whether Git resolves exactly the target project as a worktree root
    def usable?
      root = query('rev-parse', '--show-toplevel')
      root && File.realpath(root.chomp) == project
    rescue Errno::ENOENT
      false
    end

    # @return [Boolean] whether HEAD points to the dedicated branch
    def on_slice_branch?
      query('symbolic-ref', '-q', 'HEAD')&.chomp == branch_ref
    end

    # @return [Boolean] whether staging or committing could interfere with an active Git operation
    def operation_in_progress?
      OPERATION_PATHS.any? do |name|
        File.exist?(File.expand_path(run('rev-parse', '--git-path', name).chomp, project))
      end
    end

    # @param args [Array<String>] Git arguments
    # @return [String] binary standard output, or raise with Git's error
    def run(*args)
      stdout, stderr, status = self.class.git(project, *args)
      return stdout if status.success?

      detail = stderr.strip
      raise ArtifactError, "Git #{args.first} failed (#{status.exitstatus}): #{detail}"
    end

    # @param args [Array<String>] Git arguments
    # @return [String, nil] binary standard output on success
    def query(*)
      stdout, _, status = self.class.git(project, *)
      stdout if status.success?
    end

    # @param reason [String] why a Git identity cannot be prepared safely
    # @param worktree [String, nil] location of an already checked out slice branch
    # @return [Hash] snapshot fallback and details for the agent
    def fallback(reason, worktree = nil)
      { 'fallback' => 'file_manifest', 'reason' => reason, 'existing_worktree' => worktree }.compact
    end

    private

    def create_worktree(destination, base)
      path = worktree_path(destination)
      return fallback('Choose an unused worktree path outside the current checkout.') unless path

      if query('show-ref', '--quiet', '--verify', branch_ref)
        run('worktree', 'add', '--', path, branch)
      else
        ref = integration_ref(base)
        unless ref
          return fallback('The integration branch is unclear. Supply the intended base branch or use a snapshot.')
        end

        run('worktree', 'add', '-b', branch, '--', path, ref)
      end
      checkout(path)
    end

    def worktree_path(destination)
      expanded = File.expand_path(destination)
      path = File.join(File.realpath(File.dirname(expanded)), File.basename(expanded))
      return if path == project || path.start_with?("#{project}/") || File.exist?(path) || File.symlink?(path)

      path
    end

    def integration_ref(base)
      ref = base ? named_branch(base) : remote_default
      return unless ref&.start_with?('refs/heads/', 'refs/remotes/')

      ref if query('rev-parse', '--verify', "#{ref}^{commit}")
    end

    def named_branch(base)
      query('rev-parse', '--symbolic-full-name', '--verify', '--end-of-options', base)&.chomp
    end

    def remote_default
      origin = query('symbolic-ref', '-q', 'refs/remotes/origin/HEAD')&.chomp
      return origin if origin

      defaults = run('for-each-ref', '--format=%(symref)', 'refs/remotes').lines.map(&:strip).reject(&:empty?).uniq
      defaults.first if defaults.one?
    end

    def branch_worktree = self.class.worktrees(project).key(branch_ref)

    def branch_ref = "refs/heads/#{branch}"

    def checkout(path) = { 'kind' => 'git_commit', 'project' => path, 'branch' => branch }
  end
end
