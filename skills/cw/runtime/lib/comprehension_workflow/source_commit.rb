# frozen_string_literal: true

require_relative 'record_fields'
require_relative 'slice_git'

module ComprehensionWorkflow
  # Runs the commit gate for an in-progress attempt and returns its existing Source Identity shape.
  class SourceCommit
    include RecordFields

    # @param artifacts [Artifacts] active slice and its checked workflow state
    def initialize(artifacts)
      @artifacts = artifacts
      @store = artifacts.store
      @git = SliceGit.new(@store)
      @identity = SourceIdentity.new(@store)
    end

    # @param input [Hash] exact paths, source scope, commit message, and required test commands
    # @return [Hash] checked source identity or snapshot fallback
    def run(input)
      return @git.fallback('The target is not the root of a usable Git worktree.') unless @git.usable?
      return @git.fallback('Resume on the dedicated slice branch or use a snapshot.') unless @git.on_slice_branch?

      @store.synchronize do
        state = @artifacts.status
        assert(state['action'] == 'resume_attempt', 'Commit gate requires an in-progress Implementation Attempt')
        plan = @store.record(state.fetch('test_plan'))
        assert(plan['prepared_at'], 'Complete the current Test Plan before committing')
        commit(input, plan)
      end
    end

    private

    def commit(input, plan)
      return @git.fallback('A Git operation is in progress. Resolve it before using the commit gate.') if
        @git.operation_in_progress?

      head = @git.query('rev-parse', '--verify', 'HEAD')&.chomp
      return @git.fallback('The checkout has no base commit.') unless head

      paths, scope = candidate_paths(input, head)
      tests = prepared_tests(plan, scope)
      reason = unsafe_changes(paths, scope)
      return @git.fallback(reason) if reason

      test_candidate(test_commands(input, tests), paths, scope, head)
      prepare_commit(paths, scope, head, text(input, 'message'), tests)
    end

    def prepared_tests(plan, scope)
      tests = plan.fetch('cases').flat_map { |entry| entry.fetch('tests') }.map { |test| test.fetch('path') }
      covered = tests.all? { |path| @identity.covers_path?(scope, path) }
      assert(covered, 'Candidate scope must include all prepared test files')
      tests
    end

    def test_candidate(commands, paths, scope, head)
      before_tests = fingerprints(scope)
      check_tests(commands)
      assert_checkout(head)
      reason = unsafe_changes(paths, scope)
      assert(!reason, reason)
      assert(fingerprints(scope) == before_tests, 'Candidate files changed during the pre-commit tests')
    end

    def candidate_paths(input, head)
      paths = items(input, 'paths')
      scope = items(input, 'scope')
      assert(!scope.empty? && scope.uniq == scope, 'Candidate scope must contain unique project-relative paths')
      scope.each { |path| @store.project_path(path) }
      assert(paths.uniq == paths, 'Commit paths must be unique')

      paths.each { |path| validate_path(path, scope, head) }
      [paths, scope]
    end

    def validate_path(path, scope, head)
      filename = @store.project_path(path)
      assert(!path.end_with?('/') && !path.downcase.split('/').intersect?(%w[.git .comprehension-workflow]),
             "Expected an exact source file path: #{path}")
      assert(@identity.covers_path?(scope, path), "Commit path is outside the candidate scope: #{path}")
      exists_in_head = @git.query('cat-file', '-t', "#{head}:#{path}")&.chomp == 'blob'
      assert(File.file?(filename) || (!File.exist?(filename) && exists_in_head), "Expected a source file: #{path}")
    end

    def unsafe_changes(paths, scope)
      staged = changed_paths('--cached')
      return 'Unrelated staged changes are present. The index was left as-is.' unless (staged - paths).empty?
      return 'Partially staged source files are present. Review the staged and working versions first.' if
        staged.intersect?(changed_paths)

      flags = @git.run('ls-files', '-v', '-z', '--', *scope).split("\0")
      return 'Git index flags prevent checking the source scope.' if flags.grep(/\A(?:S|[a-z]) /).any?
      return 'An intended file is ignored. Use a snapshot or resolve the ignore rule.' if ignored_paths?(paths)

      scoped_changes = changed_paths('HEAD', '--', *scope) | untracked_scope(scope)
      return 'Source changes in scope are missing from the commit paths.' unless (scoped_changes - paths).empty?

      nil
    end

    def ignored_paths?(paths)
      paths.any? && !@git.run('ls-files', '--others', '--ignored', '--exclude-standard', '-z', '--', *paths).empty?
    end

    def changed_paths(*options)
      @git.run('diff', '--name-only', '--no-renames', '-z', *options).split("\0")
    end

    def test_commands(input, tests)
      commands = items(input, 'test_commands')
      assert(!commands.empty? || tests.empty?, 'Supply the required test commands before committing')
      commands.each do |argv|
        assert(argv.is_a?(Array) && !argv.empty? && argv.all? { |arg| arg.is_a?(String) && !arg.include?("\0") } &&
               !argv.first.empty?, 'Each test command must be a nonempty argument array')
      end
      commands
    end

    def check_tests(commands)
      commands.each do |argv|
        output, status = Open3.capture2e(SourceIdentity::GIT_ENV, [argv.first, argv.first], *argv.drop(1),
                                         chdir: @store.project, stdin_data: '')
        assert(status.success?, "Required test command failed (#{argv.first}):\n#{output}")
      end
    end

    def assert_checkout(head)
      assert(@git.on_slice_branch? && @git.run('rev-parse', 'HEAD').chomp == head && !@git.operation_in_progress?,
             'Git state changed during the pre-commit tests')
    end

    def fingerprints(scope)
      files = @git.run('ls-files', '--cached', '-z', '--', *scope).split("\0") + untracked_scope(scope)
      files.uniq.sort.to_h do |path|
        filename = @store.project_path(path)
        fingerprint = [Digest::SHA256.file(filename).hexdigest, File.stat(filename).mode] if File.file?(filename)
        [path, fingerprint]
      end
    end

    def prepare_commit(paths, scope, head, message, tests)
      @git.run('add', '--', *paths) unless paths.empty?
      staged = changed_paths('--cached')
      assert((staged - paths).empty?, 'The staged changes include files outside the intended commit')
      tree = @git.run('write-tree').chomp
      check_tree(tree, scope, tests)
      check_staged_bytes(tree, paths)
      return source(head, scope) if staged.empty?

      assert_checkout(head)
      @git.run('commit', '--only', '-m', message, '--', *staged)
      sha = @git.run('rev-parse', '--verify', 'HEAD').chomp
      parent_and_tree = @git.run('rev-parse', "#{sha}^", "#{sha}^{tree}").lines.map(&:chomp)
      assert(@git.on_slice_branch? && parent_and_tree == [head, tree],
             'The created commit differs from the intended candidate. Inspect it before proceeding.')
      source(sha, scope)
    end

    def check_tree(tree, scope, tests)
      assert(@git.query('diff', '--quiet', tree, '--', *scope) && untracked_scope(scope).empty?,
             'Uncommitted source in scope is outside the selected commit paths')
      files = tests | scope.select { |path| File.file?(@store.project_path(path)) }
      assert(files.all? { |path| @git.query('cat-file', '-t', "#{tree}:#{path}")&.chomp == 'blob' },
             'A prepared test or source file is missing from the candidate tree')
    end

    def untracked_scope(scope)
      @git.run('ls-files', '--others', '--exclude-standard', '-z', '--', *scope).split("\0")
          .reject { |path| path.start_with?(SourceIdentity::ARTIFACT_PREFIX) }
    end

    def check_staged_bytes(tree, paths)
      paths.each do |path|
        filename = @store.project_path(path)
        next unless File.file?(filename)

        bytes = @git.query('cat-file', 'blob', "#{tree}:#{path}")
        assert(bytes == File.binread(filename), "Git's staged bytes differ from the tested file: #{path}")
      end
    end

    def source(sha, scope)
      identity = { 'kind' => 'git_commit', 'commit' => sha, 'scope' => scope }
      assert(@identity.current?(identity), 'The Git commit does not match the current candidate scope')
      { 'source' => identity }
    end
  end
end
