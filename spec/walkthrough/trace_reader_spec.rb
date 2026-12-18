# frozen_string_literal: true

require 'json'
require 'tmpdir'
require_relative '../../skills/cw/runtime/lib/comprehension_workflow/walkthrough/error'
require_relative '../../skills/cw/runtime/lib/comprehension_workflow/walkthrough/trace_reader'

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

  it 'skips malformed JSON, non-object JSON, and missing required keys without consuming quotas' do
    trace_path = File.join(@dir, 'mixed.jsonl')
    lines = [
      '{not-json}',
      '[1, 2, 3]',
      JSON.generate('file' => 'a.rb', 'line' => 1, 'label' => 'step')
    ]
    6.times do |i|
      lines << JSON.generate('file' => 'a.rb', 'line' => 1, 'label' => "hit_#{i}", 'data' => i)
    end
    File.write(trace_path, lines.join("\n"))

    result = reader.read(trace_path)

    expect(result['skipped_lines']).to eq(3)
    expect(result['events'].length).to eq(5)
    expect(result['truncated']).to be(true)
    expect(result['truncation_reason']).to eq('per_site_limit_exceeded (max 5 per file:line)')
  end

  it 'caps total events at 50 while continuing to count skipped_lines on remaining lines' do
    trace_path = File.join(@dir, 'total_cap.jsonl')
    lines = (1..55).map do |i|
      JSON.generate('file' => "f#{i}.rb", 'line' => i, 'label' => 'step', 'data' => i)
    end
    lines << 'corrupted-tail-line'
    File.write(trace_path, lines.join("\n"))

    result = reader.read(trace_path)

    expect(result['events'].length).to eq(50)
    expect(result['skipped_lines']).to eq(1)
    expect(result['truncated']).to be(true)
    expect(result['truncation_reason']).to eq('total_events_limit_exceeded (max 50 events)')
  end

  it 'truncates serialized data payloads exceeding 2000 characters with a length indicator' do
    trace_path = File.join(@dir, 'payload_cap.jsonl')
    big_array = Array.new(600, 'abcd')
    serialized = JSON.generate(big_array)
    File.write(trace_path, JSON.generate('file' => 'big.rb', 'line' => 4, 'label' => 'big', 'data' => big_array))

    result = reader.read(trace_path)

    expect(result['truncated']).to be(true)
    expect(result['truncation_reason']).to eq('payload_truncated (max 2000 chars)')
    expect(result['events'].first['data']).to eq(
      "#{serialized[0, 2000]}... [truncated, total #{serialized.length} chars]"
    )
  end
end
