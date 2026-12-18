# frozen_string_literal: true

require_relative 'error'

module ComprehensionWorkflow
  module Walkthrough
    # Executes a shell command in its own process group with monotonic-clock timeout enforcement.
    class ProcessRunner
      POLL_INTERVAL_SECONDS = 0.05
      KILL_GRACE_SECONDS = 0.2

      # Runs cmd in chdir within a dedicated process group and terminates the group on timeout.
      #
      # @param cmd [String] shell command string
      # @param chdir [String] working directory
      # @param timeout [Numeric] positive timeout in seconds
      # @return [Hash] exit_code and timed_out flag
      def run(cmd:, chdir:, timeout:)
        validate_inputs!(cmd, chdir, timeout)
        pid = Process.spawn(cmd, chdir: chdir, pgroup: true, in: File::NULL, out: File::NULL, err: File::NULL)
        wait_with_timeout(pid, timeout.to_f)
      end

      private

      def validate_inputs!(cmd, chdir, timeout)
        if !cmd.is_a?(String) || cmd.strip.empty?
          raise Error.new('invalid_arguments', 'Command must be a non-empty string.')
        end
        raise Error.new('invalid_arguments', 'Working directory must be a valid directory.') unless chdir.is_a?(String)
        return if timeout.is_a?(Numeric) && timeout.positive?

        raise Error.new('invalid_arguments', 'Timeout must be a positive number of seconds.')
      end

      def wait_with_timeout(pid, timeout_seconds)
        deadline = monotonic_now + timeout_seconds
        loop do
          _waited, status = Process.waitpid2(pid, Process::WNOHANG)
          return { 'exit_code' => exit_code_from(status), 'timed_out' => false } if status

          break if monotonic_now >= deadline

          sleep(POLL_INTERVAL_SECONDS)
        end

        terminate_process_group(pid)
        { 'exit_code' => nil, 'timed_out' => true }
      end

      def terminate_process_group(pid)
        signal_group('TERM', pid)
        return if reaped_within?(pid, KILL_GRACE_SECONDS)

        signal_group('KILL', pid)
        reap_blocking(pid)
      end

      def reaped_within?(pid, grace_seconds)
        grace_deadline = monotonic_now + grace_seconds
        loop do
          _waited, status = Process.waitpid2(pid, Process::WNOHANG)
          return true if status
          return false if monotonic_now >= grace_deadline

          sleep(POLL_INTERVAL_SECONDS)
        end
      rescue Errno::ECHILD
        true
      end

      def signal_group(signal, pid)
        Process.kill(signal, -pid)
      rescue Errno::ESRCH
        nil
      end

      def reap_blocking(pid)
        Process.waitpid2(pid)
      rescue Errno::ECHILD
        nil
      end

      def exit_code_from(status)
        return status.exitstatus unless status.exitstatus.nil?

        128 + status.termsig
      end

      def monotonic_now
        Process.clock_gettime(Process::CLOCK_MONOTONIC)
      end
    end
  end
end
