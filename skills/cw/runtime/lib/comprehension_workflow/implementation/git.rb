# frozen_string_literal: true

require 'open3'
require_relative 'source_identity'

module ComprehensionWorkflow
  module Implementation
    # Git operations for the checkout dedicated to a slice.
    class Git
      IGNORED_UNTRACKED = %w[.agents/ .comprehension-workflow/].freeze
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
          branch_name = fields.find { |field| field.start_with?('branch ') }
          [path.delete_prefix('worktree '), branch_name&.delete_prefix('branch ')]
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

      # @param base [String, nil] developer-selected integration branch
      # @return [Hash] checkout to use
      def prepare(base = nil)
        raise ArtifactError, 'The target is not the root of a usable Git worktree.' unless usable?
        return checkout(project) if on_slice_branch?
        raise ArtifactError, 'This slice already has records here. Resume in this checkout.' if
          @store.exist?('slice.json')
        raise ArtifactError, 'Complete or abort the in-progress Git operation before switching branches.' if
          operation_in_progress?
        unless clean_workspace?
          raise ArtifactError, 'The current checkout has uncommitted changes. Commit or stash them before switching.'
        end

        occupied = branch_worktree
        if occupied
          raise ArtifactError,
                "The slice branch is already checked out at #{occupied}. Confirm ownership before resuming there."
        end

        switch_to_slice_branch(base)
      rescue Errno::ENOENT
        raise ArtifactError, 'Git is unavailable.'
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

      private

      def switch_to_slice_branch(base)
        if query('show-ref', '--quiet', '--verify', branch_ref)
          run('switch', '--', branch)
        else
          ref = integration_ref(base)
          raise ArtifactError, 'The integration branch is unclear. Supply the intended base branch.' unless ref

          run('switch', '-c', branch, ref)
        end
        checkout(project)
      end

      def clean_workspace?
        run('status', '--porcelain=v1', '-z').split("\0").none? do |entry|
          next false if entry.empty?
          next false if entry.start_with?('?? ') && ignored_untracked?(entry[3..])

          true
        end
      end

      def ignored_untracked?(path)
        IGNORED_UNTRACKED.any? { |prefix| path == prefix.delete_suffix('/') || path.start_with?(prefix) }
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
end
