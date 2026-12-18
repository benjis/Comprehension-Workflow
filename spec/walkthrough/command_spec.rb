# frozen_string_literal: true

require_relative '../../lib/comprehension_workflow/walkthrough/error'
require_relative '../../lib/comprehension_workflow/walkthrough/command'

RSpec.describe ComprehensionWorkflow::Walkthrough::Command do
  let(:session) { instance_double(ComprehensionWorkflow::Walkthrough::Session) }
  let(:command) { described_class.new('/tmp/project', session: session) }

  it 'routes begin to Session#begin when given no extra arguments' do
    expected = { 'baseline_sha' => 'abc123', 'trace_path' => '/tmp/cw-trace-0000000000000000.jsonl' }
    allow(session).to receive(:begin).and_return(expected)

    expect(command.run(['begin'])).to eq(expected)
  end

  it 'routes capture --cmd to Session#capture with the command string' do
    expected = { 'status' => 'ok', 'exit_code' => 0, 'events' => [] }
    allow(session).to receive(:capture).with(cmd: 'bundle exec rspec').and_return(expected)

    expect(command.run(['capture', '--cmd', 'bundle exec rspec'])).to eq(expected)
  end

  it 'raises invalid_arguments for unknown subcommands, extra args, or missing/empty --cmd' do
    invalid_invocations = [
      [],
      ['unknown'],
      ['begin', 'extra'],
      ['capture'],
      ['capture', '--cmd'],
      ['capture', '--cmd', '   '],
      ['capture', '--cmd', 'true', 'extra'],
      ['capture', '--timeout', '5']
    ]

    invalid_invocations.each do |args|
      expect { command.run(args) }.to raise_error(ComprehensionWorkflow::Walkthrough::Error) do |err|
        expect(err.code).to eq('invalid_arguments')
      end
    end
  end
end
