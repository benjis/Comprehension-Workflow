# frozen_string_literal: true

require 'json'
require 'tmpdir'
require_relative '../../lib/comprehension_workflow/walkthrough/error'
require_relative '../../lib/comprehension_workflow/walkthrough/trace_reader'

RSpec.describe ComprehensionWorkflow::Walkthrough::TraceReader do
  subject(:reader) { described_class.new }

  around do |example|
    Dir.mktmpdir('cw-trace-reader-') do |dir|
      @dir = dir
      example.run
    end
  end

  it 'returns empty events when the trace file does not exist or is empty' do
    missing = File.join(@dir, 'missing.jsonl')
    empty = File.join(@dir, 'empty.jsonl')
    File.write(empty, "\n  \n")

    expected = {
      'events' => [],
      'truncated' => false,
      'truncation_reason' => nil,
      'skipped_lines' => 0
    }

    expect(reader.read(missing)).to eq(expected)
    expect(reader.read(empty)).to eq(expected)
  end

  it 'parses valid 4-field JSONL lines including falsy and nil data payloads' do
    trace_path = File.join(@dir, 'trace.jsonl')
    File.write(trace_path, [
      JSON.generate('file' => 'lib/a.rb', 'line' => 10, 'label' => 'obj', 'data' => { 'x' => 1 }),
      JSON.generate('file' => 'lib/a.rb', 'line' => 12, 'label' => 'nil_val', 'data' => nil),
      JSON.generate('file' => 'lib/a.rb', 'line' => 14, 'label' => 'false_val', 'data' => false),
      JSON.generate('file' => 'lib/a.rb', 'line' => 16, 'label' => 'zero_val', 'data' => 0)
    ].join("\n"))

    result = reader.read(trace_path)

    expect(result).to eq(
      'events' => [
        { 'file' => 'lib/a.rb', 'line' => 10, 'label' => 'obj', 'data' => { 'x' => 1 } },
        { 'file' => 'lib/a.rb', 'line' => 12, 'label' => 'nil_val', 'data' => nil },
        { 'file' => 'lib/a.rb', 'line' => 14, 'label' => 'false_val', 'data' => false },
        { 'file' => 'lib/a.rb', 'line' => 16, 'label' => 'zero_val', 'data' => 0 }
      ],
      'truncated' => false,
      'truncation_reason' => nil,
      'skipped_lines' => 0
    )
  end

  it 'raises Walkthrough::Error for malformed JSON, non-object JSON, or missing required keys' do
    bad_json = File.join(@dir, 'bad.jsonl')
    File.write(bad_json, "{not-json}\n")
    expect { reader.read(bad_json) }.to raise_error(ComprehensionWorkflow::Walkthrough::Error) do |err|
      expect(err.code).to eq('invalid_trace')
    end

    non_object = File.join(@dir, 'array.jsonl')
    File.write(non_object, "[1, 2, 3]\n")
    expect { reader.read(non_object) }.to raise_error(ComprehensionWorkflow::Walkthrough::Error) do |err|
      expect(err.code).to eq('invalid_trace')
    end

    missing_data = File.join(@dir, 'missing_data.jsonl')
    File.write(missing_data, JSON.generate('file' => 'a.rb', 'line' => 1, 'label' => 'step'))
    expect { reader.read(missing_data) }.to raise_error(ComprehensionWorkflow::Walkthrough::Error) do |err|
      expect(err.code).to eq('invalid_trace')
    end
  end
end
