# frozen_string_literal: true

require_relative '../../skills/cw/runtime/lib/comprehension_workflow/walkthrough/error'
require_relative '../../skills/cw/runtime/lib/comprehension_workflow/walkthrough/command'

RSpec.describe ComprehensionWorkflow::Walkthrough::Command do
  let(:session) { instance_double(ComprehensionWorkflow::Walkthrough::Session) }
  let(:command) { described_class.new('/tmp/project', session: session) }

  it 'routes begin to Session#begin when given no extra arguments' do
    expected = { 'baseline_sha' => 'abc123', 'trace_path' => '/tmp/cw-trace-0000000000000000.jsonl' }
    allow(session).to receive(:begin).and_return(expected)

    expect(command.run(['begin'])).to eq(expected)
  end

  it 'routes abort to Session#abort when given no extra arguments' do
    expected = { 'status' => 'aborted', 'baseline_sha' => 'abc123' }
    allow(session).to receive(:abort).and_return(expected)

    expect(command.run(['abort'])).to eq(expected)
  end

  it 'routes capture --cmd with optional --timeout in any order to Session#capture' do
    expected = { 'status' => 'ok', 'exit_code' => 0, 'events' => [] }
    allow(session).to receive(:capture).with(cmd: 'bundle exec rspec', timeout: 30).and_return(expected)
    allow(session).to receive(:capture).with(cmd: 'ruby test.rb', timeout: 5.5).and_return(expected)
    allow(session).to receive(:capture).with(cmd: 'ruby test.rb', timeout: 10.0).and_return(expected)

    expect(command.run(['capture', '--cmd', 'bundle exec rspec'])).to eq(expected)
    expect(command.run(['capture', '--timeout', '5.5', '--cmd', 'ruby test.rb'])).to eq(expected)
    expect(command.run(['capture', '--cmd', 'ruby test.rb', '--timeout=10'])).to eq(expected)
  end

  it 'raises invalid_arguments for unknown subcommands, extra args, or invalid --cmd/--timeout' do
    invalid_invocations = [
      [],
      ['unknown'],
      ['begin', 'extra'],
      ['abort', 'extra'],
      ['capture'],
      ['capture', '--cmd'],
      ['capture', '--cmd', '   '],
      ['capture', '--cmd', 'true', 'extra'],
      ['capture', '--timeout', '5'],
      ['capture', '--cmd', 'true', '--timeout'],
      ['capture', '--cmd', 'true', '--timeout', '0'],
      ['capture', '--cmd', 'true', '--timeout', '-2'],
      ['capture', '--cmd', 'true', '--timeout', 'abc'],
      ['capture', '--cmd', 'true', '--unknown', '1']
    ]

    invalid_invocations.each do |args|
      expect { command.run(args) }.to raise_error(ComprehensionWorkflow::Walkthrough::Error) do |err|
        expect(err.code).to eq('invalid_arguments')
      end
    end
  end
end
