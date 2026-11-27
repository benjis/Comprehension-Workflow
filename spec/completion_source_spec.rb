# frozen_string_literal: true

require_relative '../lib/comprehension_workflow/completion_source'

RSpec.describe ComprehensionWorkflow::CompletionSource do
  it 'highlights Python and preserves escaped source on its original lines' do
    code = "def subject():\n    return \"<script>\"\n\n"
    lines = described_class.lines('path' => 'subject.py', 'code' => code)
    expect(lines.first).to include('<span class="k">def</span>')
    expect(lines[1]).to include('return', '&lt;script&gt;')
    expect(lines.map { |line| CGI.unescapeHTML(line.gsub(/<[^>]+>/, '')) }).to eq(code.lines(chomp: true))
  end
end
