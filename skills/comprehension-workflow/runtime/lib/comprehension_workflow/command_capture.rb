# frozen_string_literal: true

require 'shellwords'

module ComprehensionWorkflow
  # Runs a named executable and persists its output and exit status.
  class CommandCapture
    include RecordFields

    OUTPUT_PATH = %r{\Aversions/([^/]+)/(implementation|verification)/([1-9]\d*)/[^/]+\.log\z}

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
    # @param source [Hash, nil] source identity for an in-progress implementation capture
    # @return [Hash] saved execution record, including actual exit status
    def run(output, id, cwd, argv, source: nil)
      match = OUTPUT_PATH.match(output)
      assert(match, 'capture needs an attempt output path ending in .log')
      assert(!id.strip.empty? && !argv.empty?, 'capture requires an evidence ID and a command')
      input = { 'id' => id, 'cwd' => cwd, 'output' => output, 'command' => Shellwords.join(argv) }
      @store.synchronize do
        @recovery.validate!
        bound_capture(input.merge(capture_binding(match, source)), argv)
      end
    end

    private

    def capture_binding(match, source)
      version, phase, number = match.captures
      assert(@store.versions.last == version, 'capture requires the current design version')
      directory = "versions/#{version}/implementation"
      implementation = @store.numbered(directory).last
      assert(implementation, 'capture requires an implementation attempt')
      record = @checks.check(implementation)
      if phase == 'implementation'
        assert(implementation == "#{directory}/#{number}.json" && record['status'] == 'in_progress',
               'capture requires the current in-progress implementation attempt')
        assert(source, 'implementation capture requires --source with the source identity')
      else
        assert(record['status'] == 'ready_for_verification', 'capture requires a ready implementation candidate')
        assert(source.nil? || source == record['source'], 'supplied source does not match the implementation candidate')
        source = record['source']
      end
      { 'source' => source, 'implementation' => implementation }
    end

    def bound_capture(input, argv)
      metadata = "#{input.fetch('output')}.run.json"
      directory = @store.project_path(input.fetch('cwd'))
      assert(File.directory?(directory), 'command working directory does not exist')
      executable = executable_path(argv.first, directory)
      input['execution_sha256'] = execution_fingerprint(executable, directory)
      assert_current_source(input.fetch('source'))
      return saved_result(metadata, input) if @store.exist?(metadata)

      assert(!@store.exist?(input['output']), 'output exists without execution metadata; use a new output path')
      execute(input, metadata, argv, executable, directory)
    end

    def execute(input, metadata, argv, executable, directory)
      Tempfile.create('comprehension-command-', binmode: true) do |file|
        # Invoke the executable directly. Shell syntax is interpreted only if the caller names a shell.
        process = Process.spawn([executable, argv.first], *argv.drop(1), chdir: directory,
                                                                         in: File::NULL, out: file, err: %i[child out])
        _, status = Process.wait2(process)
        assert_current_source(input.fetch('source'))
        assert(input['execution_sha256'] == execution_fingerprint(executable, directory),
               'execution conditions changed during capture')
        file.rewind
        bytes = file.read
        record = input.merge('exit_code' => status.exitstatus || (128 + status.termsig),
                             'output_sha256' => Digest::SHA256.hexdigest(bytes)).merge(counts(bytes))
        @store.save(input.fetch('output'), bytes)
        @store.save(metadata, "#{JSON.pretty_generate(record)}\n")
        record
      end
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

    def executable_path(executable, directory)
      candidates = if executable.include?(File::SEPARATOR)
                     [File.expand_path(executable, directory)]
                   else
                     ENV.fetch('PATH', '').split(File::PATH_SEPARATOR, -1).map do |entry|
                       File.join(File.expand_path(entry, directory), executable)
                     end
                   end
      path = candidates.find { |candidate| File.file?(candidate) && File.executable?(candidate) }
      assert(path, "command executable could not be resolved: #{executable}")
      File.realpath(path)
    end

    def execution_fingerprint(executable, directory)
      # Store a digest instead of persisting potentially sensitive environment values.
      Digest::SHA256.hexdigest(Marshal.dump([executable, Digest::SHA256.file(executable).hexdigest,
                                             File.realpath(directory), ENV.to_h.sort, RUBY_DESCRIPTION]))
    end

    def counts(bytes)
      # RSpec reports examples and failures. A pending example contributes to skipped, not passed.
      summary = bytes.scrub.gsub(/\e\[[\d;]*m/,
                                 '').scan(/^(\d+) examples?, (\d+) failures?(?:, (\d+) pending)?\s*$/).last
      if summary
        total, failed, skipped = summary.map(&:to_i)
        return { 'passed' => total - failed - skipped, 'failed' => failed, 'skipped' => skipped }
      end

      {
        'passed' => nil, 'failed' => nil, 'skipped' => nil,
        'counts_note' => 'No RSpec summary was recognized. Consult the saved output.'
      }
    end
  end
end
