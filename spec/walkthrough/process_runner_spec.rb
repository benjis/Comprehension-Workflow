# frozen_string_literal: true

require 'tmpdir'
require_relative '../../skills/cw/runtime/lib/comprehension_workflow/walkthrough/error'
require_relative '../../skills/cw/runtime/lib/comprehension_workflow/walkthrough/process_runner'

RSpec.describe ComprehensionWorkflow::Walkthrough::ProcessRunner do
  subject(:runner) { described_class.new }

  around do |example|
    Dir.mktmpdir('cw-process-runner-') do |dir|
      @dir = dir
      example.run
    end
  end

  it 'returns exit_code and timed_out=false for fast exiting commands' do
    expect(runner.run(cmd: 'exit 0', chdir: @dir, timeout: 5)).to eq('exit_code' => 0, 'timed_out' => false)
    expect(runner.run(cmd: 'exit 3', chdir: @dir, timeout: 5)).to eq('exit_code' => 3, 'timed_out' => false)
  end

  it 'kills the entire process group on timeout and returns timed_out=true with nil exit_code' do
    started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    result = runner.run(cmd: 'sh -c "sleep 20 & wait"', chdir: @dir, timeout: 0.3)
    elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at

    expect(result).to eq('exit_code' => nil, 'timed_out' => true)
    expect(elapsed).to be < 3.0
  end

  it 'raises invalid_arguments when timeout is not a positive number' do
    [0, -1, 'abc', nil].each do |bad_timeout|
      expect { runner.run(cmd: 'true', chdir: @dir, timeout: bad_timeout) }
        .to raise_error(ComprehensionWorkflow::Walkthrough::Error) do |err|
          expect(err.code).to eq('invalid_arguments')
        end
    end
  end
end
