# frozen_string_literal: true

require 'fileutils'
require 'json'
require 'open3'
require 'securerandom'
require_relative 'error'
require_relative 'process_runner'
require_relative 'trace_reader'

module ComprehensionWorkflow
  module Walkthrough
    # Manages Two-Phase Capture lifecycle: Git gate, lock file, timeout execution, abort, and rollback.
    class Session
      DEFAULT_TIMEOUT = 30
      LOCK_FILENAME = 'cw-walkthrough-lock.json'
      TRACE_DIRECTORY = '/tmp'
      TRACE_PREFIX = 'cw-trace-'
      TRACE_SUFFIX = '.jsonl'
      GIT_ENV = {
        'GIT_DIR' => nil,
        'GIT_WORK_TREE' => nil,
        'GIT_INDEX_FILE' => nil,
        'GIT_OBJECT_DIRECTORY' => nil,
        'GIT_ALTERNATE_OBJECT_DIRECTORIES' => nil
      }.freeze

      # @param project [String] canonical target project path
      # @param trace_reader [TraceReader] JSONL trace reader
      # @param process_runner [ProcessRunner] subprocess group timeout runner
      def initialize(project, trace_reader: TraceReader.new, process_runner: ProcessRunner.new)
        @project = project
        @trace_reader = trace_reader
        @process_runner = process_runner
      end

      # Verifies Git repo, stale lock absence, and clean working tree, then writes lock state.
      #
      # @return [Hash{String => String}] baseline_sha and trace_path
      def begin
        baseline_sha = validate_begin_preconditions!
        lock_path = resolve_lock_path
        trace_path = generate_trace_path
        payload = {
          'baseline_sha' => baseline_sha,
          'trace_path' => trace_path
        }
        write_lock(lock_path, payload)
        payload
      end

      # Executes the test command with timeout, reads Runtime Trace events, and resets in ensure.
      #
      # @param cmd [String] shell command to run the target test case
      # @param timeout [Numeric] positive timeout in seconds
      # @return [Hash] capture status, exit code, truncation metadata, and parsed events
      def capture(cmd:, timeout: DEFAULT_TIMEOUT)
        lock_path = validate_capture_preconditions!(cmd)
        lock_data = read_lock(lock_path)
        baseline_sha = lock_data.fetch('baseline_sha')
        trace_path = lock_data.fetch('trace_path')

        begin
          run_result = @process_runner.run(cmd: cmd, chdir: @project, timeout: timeout)
          trace_result = @trace_reader.read(trace_path)
          status, exit_code = interpret_run_result(run_result)
          { 'status' => status, 'exit_code' => exit_code }.merge(trace_result)
        ensure
          rollback_and_cleanup(baseline_sha, trace_path, lock_path)
        end
      end

      # Restores the repository to the locked Baseline SHA and removes trace and lock files.
      #
      # @return [Hash{String => String}] aborted status and restored baseline_sha
      def abort
        lock_path = validate_abort_preconditions!
        lock_data = read_lock(lock_path)
        baseline_sha = lock_data.fetch('baseline_sha')
        trace_path = lock_data.fetch('trace_path')

        rollback_and_cleanup(baseline_sha, trace_path, lock_path)
        { 'status' => 'aborted', 'baseline_sha' => baseline_sha }
      end

      private

      def validate_begin_preconditions!
        ensure_git_repo!
        ensure_no_stale_lock!
        ensure_clean_working_tree!
        resolve_head_sha
      end

      def validate_capture_preconditions!(cmd)
        if !cmd.is_a?(String) || cmd.strip.empty?
          raise Error.new('invalid_arguments', 'capture requires a non-empty --cmd command.')
        end

        validate_active_lock_path!
      end

      def validate_abort_preconditions!
        validate_active_lock_path!
      end

      def validate_active_lock_path!
        ensure_git_repo!
        lock_path = resolve_lock_path
        unless File.file?(lock_path)
          raise Error.new('missing_lock', 'No active walkthrough lock found. Run walkthrough begin first.')
        end

        lock_path
      end

      def ensure_git_repo!
        stdout, _stderr, status = git('rev-parse', '--is-inside-work-tree')
        if !status.success? || stdout.strip != 'true'
          raise Error.new('not_git_repo', 'Target directory is not inside a Git repository.')
        end
      rescue Errno::ENOENT
        raise Error.new('git_error', 'Git executable is unavailable.')
      end

      def ensure_no_stale_lock!
        lock_path = resolve_lock_path
        return unless File.file?(lock_path)

        baseline_sha = safe_stale_baseline_sha(lock_path)
        raise Error.new(
          'stale_lock_present',
          'An unfinished walkthrough lock exists. Run walkthrough abort to restore the repository.',
          details: { 'baseline_sha' => baseline_sha }
        )
      end

      def safe_stale_baseline_sha(lock_path)
        data = JSON.parse(File.read(lock_path))
        return data['baseline_sha'] if data.is_a?(Hash) && data['baseline_sha'].is_a?(String)

        nil
      rescue JSON::ParserError, SystemCallError
        nil
      end

      def ensure_clean_working_tree!
        stdout, stderr, status = git('status', '--porcelain')
        raise Error.new('git_error', "Git status failed: #{stderr.strip}") unless status.success?
        return if stdout.empty?

        raise Error.new(
          'dirty_working_tree',
          'Working tree has uncommitted changes. Commit or stash them before running walkthrough.'
        )
      end

      def resolve_head_sha
        stdout, stderr, status = git('rev-parse', '--verify', 'HEAD')
        raise Error.new('git_error', "Unable to resolve HEAD commit: #{stderr.strip}") unless status.success?

        stdout.strip
      end

      def resolve_lock_path
        stdout, stderr, status = git('rev-parse', '--git-path', LOCK_FILENAME)
        raise Error.new('git_error', "Unable to resolve lock path: #{stderr.strip}") unless status.success?

        File.expand_path(stdout.strip, @project)
      end

      def generate_trace_path
        File.join(TRACE_DIRECTORY, "#{TRACE_PREFIX}#{SecureRandom.hex(8)}#{TRACE_SUFFIX}")
      end

      def write_lock(lock_path, payload)
        FileUtils.mkdir_p(File.dirname(lock_path))
        File.write(lock_path, "#{JSON.pretty_generate(payload)}\n")
      end

      def read_lock(lock_path)
        data = JSON.parse(File.read(lock_path))
        if !data.is_a?(Hash) || !data['baseline_sha'].is_a?(String) || !data['trace_path'].is_a?(String)
          raise Error.new('git_error', 'Walkthrough lock file is invalid.')
        end

        data
      rescue JSON::ParserError => e
        raise Error.new('git_error', "Walkthrough lock file is unreadable: #{e.message}")
      end

      def interpret_run_result(run_result)
        return ['timeout', nil] if run_result['timed_out']

        exit_code = run_result.fetch('exit_code')
        status = exit_code.zero? ? 'ok' : 'test_failed'
        [status, exit_code]
      end

      def rollback_and_cleanup(baseline_sha, trace_path, lock_path)
        _stdout, stderr, status = git('reset', '--hard', baseline_sha)
        raise Error.new('git_error', "Git reset failed: #{stderr.strip}") unless status.success?

        ensure_clean_after_reset!
      ensure
        FileUtils.rm_f(trace_path)
        FileUtils.rm_f(lock_path)
      end

      def ensure_clean_after_reset!
        stdout, stderr, status = git('status', '--porcelain')
        raise Error.new('git_error', "Git status failed after reset: #{stderr.strip}") unless status.success?
        return if stdout.empty?

        raise Error.new('git_error', "Working tree is still dirty after reset: #{stdout.strip}")
      end

      def git(*)
        Open3.capture3(GIT_ENV, 'git', '--literal-pathspecs', '-C', @project, *, binmode: true)
      end
    end
  end
end
