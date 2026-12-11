# frozen_string_literal: true

require 'json'
require_relative '../command_capture'
require_relative '../record_fields'
require_relative 'git'

module ComprehensionWorkflow
  module Implementation
    # Runs tests, captures output, commits selected paths, and writes source-bound test_runs in one step.
    class CommitGate
      include RecordFields

      PERMITTED_ACTIONS = %w[implement repair repair_after_block refresh_candidate record_completion].freeze

      # @param artifacts [Artifacts] active slice and its checked workflow state
      def initialize(artifacts)
        @artifacts = artifacts
        @store = artifacts.store
        @git = Git.new(@store)
        @identity = SourceIdentity.new(@store)
      end

      # @param input [Hash] exact paths, source scope, commit message, and required test commands
      # @return [Hash] source identity and persisted test_runs for the next implementation record
      def run(input)
        raise ArtifactError, 'The target is not the root of a usable Git worktree.' unless @git.usable?
        raise ArtifactError, 'Resume on the dedicated slice branch before committing.' unless @git.on_slice_branch?
        raise ArtifactError, 'A Git operation is in progress. Resolve it before using the commit gate.' if
          @git.operation_in_progress?

        @store.synchronize do
          state = @artifacts.status
          assert(PERMITTED_ACTIONS.include?(state['action']),
                 'Commit gate requires an active Implementation or Refinement phase')
          plan = @store.record(state.fetch('test_plan'))
          assert(plan['prepared_at'], 'Complete the current Test Plan before committing')
          execute_gate(input, plan, state.fetch('version'))
        end
      end

      private

      def execute_gate(input, plan, version)
        head = @git.query('rev-parse', '--verify', 'HEAD')&.chomp
        raise ArtifactError, 'The checkout has no base commit.' unless head

        paths, scope = candidate_paths(input, head)
        tests = prepared_tests(plan, scope)
        validate_workspace(paths, scope)
        captures = run_test_commands(test_commands(input, tests), paths, scope, head)
        source = prepare_commit(paths, scope, head, text(input, 'message'), tests)
        { 'source' => source, 'test_runs' => persist_captures(captures, source, version) }
      end

      def prepared_tests(plan, scope)
        tests = plan.fetch('cases').flat_map { |entry| entry.fetch('tests') }.map { |test| test.fetch('path') }
        assert(tests.all? { |path| @identity.covers_path?(scope, path) },
               'Candidate scope must include all prepared test files')
        tests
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

      def validate_workspace(paths, scope)
        staged = changed_paths('--cached')
        assert((staged - paths).empty?, 'Unrelated staged changes are present. The index was left as-is.')
        assert(!staged.intersect?(changed_paths),
               'Partially staged source files are present. Review the staged and working versions first.')
        flags = @git.run('ls-files', '-v', '-z', '--', *scope).split("\0")
        assert(flags.grep(/\A(?:S|[a-z]) /).empty?, 'Git index flags prevent checking the source scope.')
        assert(!ignored_paths?(paths), 'An intended file is ignored. Resolve the ignore rule before committing.')
        scoped_changes = changed_paths('HEAD', '--', *scope) | untracked_scope(scope)
        assert((scoped_changes - paths).empty?, 'Source changes in scope are missing from the commit paths.')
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

      def run_test_commands(commands, paths, scope, head)
        before_tests = fingerprints(scope)
        captures = commands.map do |argv|
          result = CommandCapture.run_command(argv, chdir: @store.project, env: SourceIdentity::GIT_ENV)
          assert(result['exit_code'].zero?,
                 "Required test command failed (#{argv.first}):\n#{result.fetch('bytes')}")
          result
        end
        assert_checkout(head)
        validate_workspace(paths, scope)
        assert(fingerprints(scope) == before_tests, 'Candidate files changed during the pre-commit tests')
        captures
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
        return verified_source(head, scope) if staged.empty?

        assert_checkout(head)
        @git.run('commit', '--only', '-m', message, '--', *staged)
        sha = @git.run('rev-parse', '--verify', 'HEAD').chomp
        parent_and_tree = @git.run('rev-parse', "#{sha}^", "#{sha}^{tree}").lines.map(&:chomp)
        assert(@git.on_slice_branch? && parent_and_tree == [head, tree],
               'The created commit differs from the intended candidate. Inspect it before proceeding.')
        verified_source(sha, scope)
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

      def verified_source(sha, scope)
        identity = { 'kind' => 'git_commit', 'commit' => sha, 'scope' => scope }
        assert(@identity.current?(identity), 'The Git commit does not match the current candidate scope')
        identity
      end

      def persist_captures(captures, source, version)
        last = @store.numbered("versions/#{version}/implementation").last
        next_number = last ? File.basename(last, '.json').to_i + 1 : 1
        implementation_path = "versions/#{version}/implementation/#{next_number}.json"
        directory = "versions/#{version}/implementation/#{next_number}"
        offset = next_log_index(directory)
        captures.map.with_index(offset) do |captured, index|
          save_capture(directory, index, captured, source, implementation_path)
        end
      end

      def next_log_index(directory)
        existing = @store.persisted_paths.filter_map do |path|
          match = %r{\A#{Regexp.escape(directory)}/run-(\d+)\.log\z}.match(path)
          match[1].to_i if match
        end
        (existing.max || 0) + 1
      end

      def save_capture(directory, index, captured, source, implementation_path)
        id = format('RUN-%03d', index)
        output = "#{directory}/run-#{format('%03d', index)}.log"
        bytes = captured.delete('bytes')
        record = captured.merge('id' => id, 'cwd' => '.', 'output' => output,
                                'implementation' => implementation_path, 'source' => source)
        @store.save(output, bytes)
        @store.save("#{output}.run.json", "#{JSON.pretty_generate(record)}\n")
        record
      end
    end
  end
end
