# frozen_string_literal: true

require 'shellwords'
require_relative 'source_identity'

module ComprehensionWorkflow
  module Implementation
    # Runs a named executable and persists its output and exit status.
    class CommandCapture
      include RecordFields

      OUTPUT_PATH = %r{\Aversions/([^/]+)/(implementation|verification)/([1-9]\d*)/[^/]+\.log\z}

      # Runs a command directly and captures its bytes, exit status, execution fingerprint, and counts.
      #
      # @param argv [Array<String>] executable and arguments
      # @param chdir [String] absolute working directory
      # @param env [Hash] optional environment overrides
      # @return [Hash] captured output bytes and execution metadata
      def self.run_command(argv, chdir:, env: {})
        executable = resolve_executable(argv.first, chdir)
        fingerprint = execution_fingerprint(executable, chdir)
        bytes, exit_code = spawn_and_capture(executable, argv, chdir, env)
        raise ArtifactError, 'execution conditions changed during capture' unless
          fingerprint == execution_fingerprint(executable, chdir)

        {
          'command' => Shellwords.join(argv),
          'exit_code' => exit_code,
          'execution_sha256' => fingerprint,
          'output_sha256' => Digest::SHA256.hexdigest(bytes),
          'bytes' => bytes
        }.merge(counts(bytes))
      end

      def self.resolve_executable(executable, directory)
        candidates = if executable.include?(File::SEPARATOR)
                       [File.expand_path(executable, directory)]
                     else
                       ENV.fetch('PATH', '').split(File::PATH_SEPARATOR, -1).map do |entry|
                         File.join(File.expand_path(entry, directory), executable)
                       end
                     end
        path = candidates.find { |candidate| File.file?(candidate) && File.executable?(candidate) }
        raise ArtifactError, "command executable could not be resolved: #{executable}" unless path

        File.realpath(path)
      end

      def self.spawn_and_capture(executable, argv, directory, env)
        Tempfile.create('comprehension-command-', binmode: true) do |file|
          process = Process.spawn(env, [executable, argv.first], *argv.drop(1),
                                  chdir: directory, in: File::NULL, out: file, err: %i[child out])
          _, status = Process.wait2(process)
          file.rewind
          [file.read, status.exitstatus || (128 + status.termsig)]
        end
      end
      private_class_method :spawn_and_capture

      def self.execution_fingerprint(executable, directory)
        Digest::SHA256.hexdigest(Marshal.dump([executable, Digest::SHA256.file(executable).hexdigest,
                                               File.realpath(directory), ENV.to_h.sort, RUBY_DESCRIPTION]))
      end
      private_class_method :execution_fingerprint

      def self.counts(bytes)
        summary = bytes.scrub.gsub(/\e\[[\d;]*m/, '')
                       .scan(/^(\d+) examples?, (\d+) failures?(?:, (\d+) pending)?\s*$/).last
        if summary
          total, failed, skipped = summary.map(&:to_i)
          return { 'passed' => total - failed - skipped, 'failed' => failed, 'skipped' => skipped }
        end

        {
          'passed' => nil, 'failed' => nil, 'skipped' => nil,
          'counts_note' => 'No RSpec summary was recognized. Consult the saved output.'
        }
      end
      private_class_method :counts

      # @param store [ArtifactStore] target project and evidence directory
      def initialize(store)
        @store = store
        @source = SourceIdentity.new(store)
        @checks = RecordChecks.new(store)
        @recovery = RecoveryChecks.new(store, @checks)
      end

      # @param output [String] artifact-relative output path
      # @param id [String] evidence ID used by its report
      # @param cwd [String] project-relative command working directory
      # @param argv [Array<String>] executable and arguments
      # @param source [Hash, nil] optional source identity check against the candidate
      # @return [Hash] saved execution record, including actual exit status
      def run(output, id, cwd, argv, source: nil)
        match = OUTPUT_PATH.match(output)
        assert(match, 'capture needs a verification output path ending in .log')
        assert(!id.strip.empty? && !argv.empty?, 'capture requires an evidence ID and a command')
        input = { 'id' => id, 'cwd' => cwd, 'output' => output, 'command' => Shellwords.join(argv) }
        @store.synchronize do
          @recovery.validate!
          bound_capture(input.merge(capture_binding(match, source)), argv)
        end
      end

      private

      def capture_binding(match, source)
        version, phase, = match.captures
        assert(@store.versions.last == version, 'capture requires the current design version')
        assert(phase == 'verification', 'use commit-source to capture implementation test runs')
        directory = "versions/#{version}/implementation"
        implementation = @store.numbered(directory).last
        assert(implementation, 'capture requires an implementation attempt')
        record = @checks.check(implementation)
        assert(record['status'] == 'ready_for_verification', 'capture requires a ready implementation candidate')
        assert(source.nil? || source == record['source'], 'supplied source does not match the implementation candidate')
        { 'source' => record['source'], 'implementation' => implementation }
      end

      def bound_capture(input, argv)
        metadata = "#{input.fetch('output')}.run.json"
        directory = @store.project_path(input.fetch('cwd'))
        assert(File.directory?(directory), 'command working directory does not exist')
        executable = self.class.resolve_executable(argv.first, directory)
        input['execution_sha256'] = Digest::SHA256.hexdigest(
          Marshal.dump([executable, Digest::SHA256.file(executable).hexdigest,
                        File.realpath(directory), ENV.to_h.sort, RUBY_DESCRIPTION])
        )
        assert_current_source(input.fetch('source'))
        return saved_result(metadata, input) if @store.exist?(metadata)

        assert(!@store.exist?(input['output']), 'output exists without execution metadata; use a new output path')
        execute(input, metadata, argv, directory)
      end

      def execute(input, metadata, argv, directory)
        captured = self.class.run_command(argv, chdir: directory)
        assert_current_source(input.fetch('source'))
        assert(input['execution_sha256'] == captured.fetch('execution_sha256'),
               'execution conditions changed during capture')
        bytes = captured.delete('bytes')
        record = input.merge(captured)
        @store.save(input.fetch('output'), bytes)
        @store.save(metadata, "#{JSON.pretty_generate(record)}\n")
        record
      end

      def saved_result(metadata, input)
        previous = @store.record(metadata)
        assert(previous.slice(*input.keys) == input,
               'capture path already contains another source, candidate, or execution context; use a new output path')
        actual = Digest::SHA256.hexdigest(@store.read(input.fetch('output')))
        assert(previous['output_sha256'] == actual, 'captured output SHA-256 changed')
        previous
      end

      def assert_current_source(source)
        assert(@source.current?(source), 'capture source does not match the current workspace')
      end
    end
  end
end
