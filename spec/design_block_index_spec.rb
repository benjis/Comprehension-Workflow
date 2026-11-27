# frozen_string_literal: true

require 'open3'
require 'tmpdir'
require_relative '../lib/comprehension_workflow/artifacts'

RSpec.describe 'Design Block Index' do
  let(:artifacts) { ComprehensionWorkflow::Artifacts.new(@project, 'example') }
  let(:error) { ComprehensionWorkflow::ArtifactError }
  let(:refund) { File.read(File.join(__dir__, 'fixtures/design_index/refund-design-draft.md'), encoding: 'UTF-8') }
  let(:minimal) do
    <<~MARKDOWN
      # Selection

      ## Design Rationale

      ## Structured Behavioral Pseudocode

      ```text
      Selection
        select() -> Result
          BLOCK-001 | Choose | Rationale —
          return selected item
      ```
    MARKDOWN
  end

  around do |example|
    Dir.mktmpdir('design-index-spec') do |project|
      @project = project
      example.run
    end
  end

  before do
    artifacts.create('slice_id' => 'example', 'title' => 'Selection', 'goal' => 'Choose an item',
                     'scope' => 'An example', 'created_at' => '2026-11-26T00:00:00Z')
  end

  def index(draft, version = 'v1.0')
    saved = artifacts.draft(version, draft)
    artifacts.design_index(version, saved.fetch('sha256'))
  end

  def range(first, last)
    { 'start_line' => first, 'end_line' => last }
  end

  def whole_method(draft, block)
    bounds = block.fetch('method_range')
    draft.lines[(bounds['start_line'] - 1)...bounds['end_line']]
  end

  def cli(*arguments)
    executable = File.expand_path('../bin/comprehension-artifacts', __dir__)
    Open3.capture3(RbConfig.ruby, executable, '--project', @project, '--slice', 'example', *arguments)
  end

  it 'binds each query to one saved design version and its exact SHA-256' do
    first = artifacts.draft('v1.0', minimal)
    later = artifacts.draft('v2.0', minimal.sub('Choose', 'Select'))
    expect(artifacts.design_index('v1.0', first['sha256']).fetch('design')).to eq(first)
    expect(artifacts.design_index('v2.0', later['sha256']).fetch('blocks').first).to include('title' => 'Select')
    expect { artifacts.design_index('v2.0', first['sha256']) }.to raise_error(error, /v2\.0.*SHA-256/)
    expect { artifacts.design_index('v1.0', '123') }.to raise_error(error, /SHA-256/)
    expect { artifacts.design_index('../v1.0', first['sha256']) }.to raise_error(error, /design version/i)
    expect { artifacts.design_index('v3.0', first['sha256']) }.to raise_error(error, %r{versions/v3\.0/draft\.md})

    File.binwrite(artifacts.store.path(first['path']), "\xff".b)
    expect { artifacts.design_index('v1.0', first['sha256']) }.to raise_error(error, /v1\.0.*UTF-8/)
  end

  it 'returns document-ordered identifiers and inclusive source ranges' do
    original = index(refund)
    blocks = original.fetch('blocks')
    expect(blocks.map { |block| block['id'] }).to eq(%w[BLOCK-001 BLOCK-002 BLOCK-003 BLOCK-004 BLOCK-005])
    expect(blocks.map { |block| block['range'] }).to eq([range(40, 45), range(48, 59), range(62, 71),
                                                         range(74, 83), range(90, 93)])
    expect(blocks.map { |block| block['marker_line'] }).to eq([39, 47, 61, 73, 89])
    refund_signature = 'refund(payment_id, amount, currency, request_id) -> RefundResult'
    expect(blocks[2]).to include('title' => '计算可退余额', 'component' => 'RefundService',
                                 'method_signature' => refund_signature,
                                 'rationale_ids' => %w[RATIONALE-001 RATIONALE-002])
    expect(blocks[0]['rationale_ids']).to be_empty
    expect(blocks[4]).to include('component' => 'RefundLedger', 'method_range' => range(87, 93))
    expect(original.fetch('rationales')).to eq([
                                                 { 'id' => 'RATIONALE-001', 'title' => '退款总额以已收款金额为上限',
                                                   'range' => range(26, 28) },
                                                 { 'id' => 'RATIONALE-002', 'title' => '在同一把锁内检查并保存结果',
                                                   'range' => range(30, 32) }
                                               ])

    crlf = index(refund.gsub("\n", "\r\n"), 'v2.0')
    expect(crlf.slice('blocks', 'rationales')).to eq(original.slice('blocks', 'rationales'))
    expect(crlf.dig('design', 'sha256')).not_to eq(original.dig('design', 'sha256'))
  end

  it 'selects formal sections via localized headings and ignores examples and comments' do
    draft = <<~MARKDOWN
      ## 目的
      ~~~~markdown
      ## Design Rationale
      ```text
      ## Structured Behavioral Pseudocode
      ```
      ~~~~

      <!--
      ## Design Rationale
      ### RATIONALE-001 · Duplicate
      -->
      ## 理由 <!-- cw:design-rationale -->
      ### RATIONALE-001 · Actual
      Explain the choice.

      ## 処理 <!-- cw:structured-pseudocode -->
      <!--
      ```
      Invalid example
      ```
      -->
      ```ruby
      # Code sample
      ```

      ```
      Example::Component
        choose() -> Result
          BLOCK-001 | Actual | Rationale RATIONALE-001
          return selected item
          ## Design Rationale
      ```

      ### Examples
      ```text
      Example
        wrong() -> Result
          BLOCK-001 | Example | Rationale RATIONALE-999
          return example
      ```
    MARKDOWN
    result = index(draft)
    expect(result.fetch('blocks')).to contain_exactly(include('id' => 'BLOCK-001', 'component' => 'Example::Component'))
    expect(result.fetch('rationales')).to contain_exactly(include('id' => 'RATIONALE-001', 'title' => 'Actual'))
  end

  it 'uses Setext headings as top-level section boundaries' do
    draft = <<~MARKDOWN
      ## Design Rationale
      ### RATIONALE-001 · Actual
      Explain the choice.

      Rationale Appendix
      ------------------
      Outside the formal section.

      ## Structured Behavioral Pseudocode

      ```text
      Selection
        choose() -> Result
          BLOCK-001 | Actual | Rationale RATIONALE-001
          return selected item
      ```

      Method Appendix
      ---------------
      ```
      Example
        wrong() -> Result
          BLOCK-002 | Example | Rationale —
          return example
      ```
    MARKDOWN
    actual = index(draft)
    expect(actual.fetch('blocks')).to contain_exactly(include('id' => 'BLOCK-001'))
    expect(actual.fetch('rationales')).to contain_exactly(include('range' => range(2, 3)))

    setext = draft.sub('## Design Rationale', "Design Rationale\n----------------")
                  .sub('## Structured Behavioral Pseudocode', "Structured Behavioral Pseudocode\n---")
    expect(index(setext, 'v2.0').fetch('blocks')).to contain_exactly(include('id' => 'BLOCK-001'))
  end

  it 'indexes the original refund draft and its unlabelled copy identically' do
    sha = '29a28551aed82415261a8bed1ae3d37efff3b61aec6ed9dd3da180f768b0a161'
    expect(Digest::SHA256.hexdigest(refund)).to eq(sha)

    copy = refund.gsub(/^```text$/, '```')
    expect(refund.lines.zip(copy.lines).each_index.reject { |i| refund.lines[i] == copy.lines[i] }).to eq([35, 85])
    actual = index(refund)
    unlabelled = index(copy, 'v2.0')
    expect(actual.dig('design', 'sha256')).to eq(sha)
    expect(unlabelled.dig('design', 'sha256')).to eq(Digest::SHA256.hexdigest(copy))
    expect(unlabelled.dig('design', 'sha256')).not_to eq(sha)
    expect(unlabelled.slice('blocks', 'rationales')).to eq(actual.slice('blocks', 'rationales'))

    expect { index(refund.sub('Rationale —', 'Rationale RATIONALE-999'), 'v3.0') }
      .to raise_error(error, /39:.*BLOCK-001.*RATIONALE-999/)
    expect { index(copy.sub('Rationale —', 'Rationale RATIONALE-999'), 'v4.0') }
      .to raise_error(error, /39:.*BLOCK-001.*RATIONALE-999/)
  end

  it 'preserves the full method around block boundaries across control-flow scopes' do
    blocks = index(refund).fetch('blocks')
    expect(blocks[1..3].map { |block| block['method_range'] }).to eq(Array.new(3, range(37, 83)))
    expect(whole_method(refund, blocks[2])).to eq(refund.lines[36..82])
    expect(whole_method(refund, blocks[2]).join.force_encoding('UTF-8')).to include(
      "    在 RefundLedger 的付款锁内\n", "        else\n",
      "      for each 该笔付款中已记账的退款\n", "      entry = RefundLedger.append_refund(\n"
    )

    nested = minimal.sub('          return selected item'.strip, <<~BODY.chomp.gsub("\n", "\n    "))
      within transaction
        if ready
          for each item
            BLOCK-002 | Save | Rationale —
            save item
        else
          BLOCK-003 | Exit early | Rationale —
          return unavailable
        BLOCK-004 | Complete | Rationale —
        return saved
    BODY
    nested_blocks = index(nested, 'v2.0').fetch('blocks')
    expect(nested_blocks.map { |block| block['id'] }).to eq(%w[BLOCK-001 BLOCK-002 BLOCK-003 BLOCK-004])
    expect(nested_blocks.map { |block| whole_method(nested, block).join }.uniq).to eq([nested.lines[7..19].join])
    expect(whole_method(nested, nested_blocks[1]).join).to include("        for each item\n", "      else\n")
  end

  it 'reports duplicate identifiers, missing references and malformed methods with source lines' do
    duplicate_block = "return selected item\n    BLOCK-001 | Duplicate | Rationale —\n    return"
    duplicate_rationales = "## Design Rationale\n### RATIONALE-001 · One\nWhy\n### RATIONALE-001 · Two\nWhy\n"
    invalid = [
      [minimal.sub('return selected item', duplicate_block), /BLOCK-001.*(?:10.*12|12.*10)/],
      [minimal.sub("## Design Rationale\n", duplicate_rationales), /RATIONALE-001.*(?:4.*6|6.*4)/],
      [minimal.sub('Rationale —', 'Rationale RATIONALE-999'), /10:.*BLOCK-001.*RATIONALE-999/],
      [minimal.sub('Rationale —', 'Rationale RATIONALE-001,'), /10:.*BLOCK-001/],
      [minimal.sub("    return selected item\n", ''), /10:.*BLOCK-001/],
      [minimal.sub('    return selected item', '      return selected item'), /10:.*BLOCK-001/],
      [minimal.sub('  select() -> Result', '  select'), /9:.*signature/i],
      [minimal.lines[0...-1].join, /7:.*fence/i],
      [minimal.sub('## Design Rationale', '## Other'), /Design Rationale/],
      [minimal.sub('## Design Rationale', "## Design Rationale\n\n## Design Rationale"), /Design Rationale/],
      [minimal.sub("## Design Rationale\n", "## Design Rationale\n### RATIONALE-001 ·\nWhy\n"), /4:.*RATIONALE-001/],
      [minimal.sub("## Design Rationale\n", "## Design Rationale\n### RATIONALE-001 · Empty\n"), /4:.*RATIONALE-001/],
      [minimal.sub("## Design Rationale\n", "## Design Rationale\n### RATIONALE-001 · Empty\n" \
                                            "<!-- cw:design-rationale -->\n"), /4:.*RATIONALE-001.*explanation/]
    ]
    invalid.each_with_index do |(draft, message), i|
      expect { index(draft, "v#{i + 1}.0") }.to raise_error(error, message), "case #{i + 1}"
    end
  end

  it 'reports CLI errors on stderr without returning partial JSON' do
    design = artifacts.draft('v1.0', minimal)
    stdout, stderr, status = cli('design-index', 'v1.0', design['sha256'])
    expect(status).to be_success
    expect(stderr).to be_empty
    expect(JSON.parse(stdout)).to include('design' => design, 'rationales' => [])

    bad = artifacts.draft('v2.0', minimal.sub('Rationale —', 'Rationale RATIONALE-999'))
    stdout, stderr, status = cli('design-index', 'v2.0', bad['sha256'])
    expect(status).not_to be_success
    expect(stdout).to be_empty
    expect(stderr).to match(%r{versions/v2\.0/draft\.md:10:.*BLOCK-001.*RATIONALE-999})

    stdout, stderr, status = cli('design-index', 'v2.0')
    expect(status).not_to be_success
    expect(stdout).to be_empty
    expect(stderr).to include('Incorrect number of arguments')
  end
end
