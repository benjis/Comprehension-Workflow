# frozen_string_literal: true

require 'tmpdir'
require_relative '../lib/comprehension_workflow/review_server'

module ReviewHtmlSpecFixtures
  RETRY_DRAFT = File.join(__dir__, 'fixtures/review_html/retry-review.md')
  DRAFT = <<~MARKDOWN
    # Refund <review>

    ## Purpose

    Read a **refund** under its payment lock.

    <script>globalThis.unexpected = true</script>
    <img src="https://example.test/raw.png">
    ![remote](https://example.test/markdown.png)
    [external](https://example.test/page)

    ## Design Rationale

    ### RATIONALE-001 · Use one lock

    A retry sees the committed result.

    ### RATIONALE-002 · Keep the original result

    The same request returns what was first saved.

    ## Structured Behavioral Pseudocode

    ~~~text
    Refunds
      reserve(payment: Payment) -> Refund
        BLOCK-001 | Read under lock | Rationale RATIONALE-001
        with payment.lock
          if payment.refund
            return payment.refund
          else
            BLOCK-002 | Save under lock | Rationale RATIONALE-001, RATIONALE-002
            return payment.save_refund
    ~~~

    ## Critical Invariants

    Preserve the first result.
  MARKDOWN
end

RSpec.describe ComprehensionWorkflow::ReviewHtml do
  around do |example|
    Dir.mktmpdir do |project|
      @project = project
      @artifacts = ComprehensionWorkflow::Artifacts.new(project, 'review-spec')
      @artifacts.create('slice_id' => 'review-spec', 'title' => 'Refund', 'goal' => 'Read a refund',
                        'scope' => 'Read-only review', 'created_at' => '2026-11-26T10:00:00Z')
      example.run
    end
  end

  def render(identity)
    version, digest = identity.values_at('version', 'sha256')
    index = @artifacts.design_index(version, digest)
    described_class.render(@artifacts.store.read_design(version).last, index)
  end

  it 'renders a multilingual design from its saved identity' do
    draft = File.read(ReviewHtmlSpecFixtures::RETRY_DRAFT, encoding: 'UTF-8')
    identity = @artifacts.draft('v1.0', draft)
    html = render(identity)

    expect(html).to include(identity.fetch('sha256'), 'review-spec', '在锁内检查历史', 'id="BLOCK-003"', 'id="RATIONALE-003"',
                            '在决定中保存请求摘要')
    expect(html.scan(/<pre\b/).length).to be >= 3
  end

  {
    'settle-payment' => [%w[RESPONSIBILITY-001 RESPONSIBILITY-003 DATA-STRUCTURE-001 RATIONALE-001 BLOCK-003], 1],
    'validate-stock-rows' => [%w[RESPONSIBILITY-002 DATA-STRUCTURE-002 RATIONALE-001 BLOCK-002], 1],
    'export-count-label' => [%w[BLOCK-001], 0]
  }.each do |name, (targets, table_count)|
    it "prepares and renders the #{name} design example with its review targets" do
      draft = File.read(File.join(__dir__, 'fixtures/design_drafts', "#{name}.md"), encoding: 'UTF-8')
      identity = @artifacts.draft('v1.0', draft)

      expect(@artifacts.review('v1.0').fetch('design')).to eq(identity)
      html = render(identity)
      expect(html).to include(*targets.map { |id| %(data-annotate="#{id}") })
      expect(html).to include(*targets.map { |id| %(id="#{id}") })
      expect(html.scan('<table>').size).to eq(table_count)
    end
  end

  it 'keeps the full method together and links blocks and rationales both ways' do
    identity = @artifacts.draft('v1.0', ReviewHtmlSpecFixtures::DRAFT)
    html = render(identity)
    expect(html).to include('Purpose</h2>', 'Read a', 'Critical Invariants</h2>', 'Preserve the first result.')

    code = html.match(%r{<pre\b[^>]*>(.*?)</pre>}m)[1]
    expect(code).to include("    with payment.lock\n      if payment.refund\n        return payment.refund\n      " \
                            "else\n", '        return payment.save_refund')
    expect(code.index('id="BLOCK-001"')).to be < code.index('id="BLOCK-002"')
    expect(code).to include('href="#RATIONALE-001"', 'href="#RATIONALE-002"')
    expect(html).to include('id="RATIONALE-001"', 'id="RATIONALE-002"')
    expect(html.scan('href="#BLOCK-002"').length).to eq(3)
    expect(html.scan('href="#BLOCK-001"').length).to eq(2)
  end

  it 'outputs a self-contained UTF-8 document and displays active markup as text' do
    identity = @artifacts.draft('v1.0', ReviewHtmlSpecFixtures::DRAFT)
    html = render(identity)
    expect(html).to start_with('<!doctype html>')
    expect(html).to include('charset="utf-8"', '<style>', '&lt;script&gt;', '&lt;img src=', '![remote]',
                            '[external](https://example.test/page)')
    expect(html).not_to match(/<(img|iframe|link)\b/i)
    script = html[%r{<script>(.*?)</script>}m, 1]
    expect(html).to include("sha256-#{Digest::SHA256.base64digest(script)}")
    expect(html.scan('<script>').size).to eq(1)
    expect(html.scan(/href="([^"]+)"/).flatten).to all(start_with('#'))
  end
end
