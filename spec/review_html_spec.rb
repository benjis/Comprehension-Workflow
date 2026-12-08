# frozen_string_literal: true

require 'fileutils'
require 'open3'
require 'rbconfig'
require 'tmpdir'
require_relative '../lib/comprehension_workflow/artifacts'

module ReviewHtmlSpecFixtures
  CLI = File.expand_path('../bin/comprehension-artifacts', __dir__)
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

RSpec.describe 'review-html' do
  around do |example|
    Dir.mktmpdir do |project|
      @project = project
      @artifacts = ComprehensionWorkflow::Artifacts.new(project, 'review-spec')
      @artifacts.create('slice_id' => 'review-spec', 'title' => 'Refund', 'goal' => 'Read a refund',
                        'scope' => 'Read-only review', 'created_at' => '2026-11-26T10:00:00Z')
      example.run
    end
  end

  def run_cli(version, digest)
    Open3.capture3(RbConfig.ruby, ReviewHtmlSpecFixtures::CLI, '--project', @project, '--slice', 'review-spec',
                   'review-html', version, digest)
  end

  def slice_files
    Dir.glob('**/*', File::FNM_DOTMATCH, base: @artifacts.store.root).sort.to_h do |path|
      absolute = File.join(@artifacts.store.root, path)
      [path, File.file?(absolute) ? File.binread(absolute) : :directory]
    end
  end

  it 'renders the specified draft even after it has been superseded' do
    first = @artifacts.draft('v1.0', ReviewHtmlSpecFixtures::DRAFT)
    second = @artifacts.draft('v2.0', ReviewHtmlSpecFixtures::DRAFT.sub('Refund <review>', 'Revised refund'))

    [[first, 'Refund &lt;review&gt;'], [second, 'Revised refund']].each do |identity, title|
      html, error, status = run_cli(*identity.values_at('version', 'sha256'))
      expect(status).to be_success, error
      expect(html).to include(identity.fetch('sha256'), 'review-spec', identity.fetch('version'), title)
    end
  end

  it 'renders an approved multilingual design from its saved identity' do
    draft = File.read(ReviewHtmlSpecFixtures::RETRY_DRAFT, encoding: 'UTF-8')
    version, digest = @artifacts.draft('v1.0', draft).values_at('version', 'sha256')
    review = @artifacts.review(version)
    @artifacts.decision(version, digest, 'approve',
                        'human_response' => 'Approve', 'policy_sha256' => review.dig('policy_snapshot', 'sha256'))
    html, error, status = run_cli(version, digest)

    expect(status).to be_success, error
    expect(html).to include(digest, 'review-spec', '在锁内检查历史', 'id="BLOCK-003"', 'id="RATIONALE-003"',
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
      html = @artifacts.review_html('v1.0', identity.fetch('sha256'))
      expect(html).to include(*targets.map { |id| %(id="#{id}") })
      expect(html.scan('<table>').size).to eq(table_count)
    end
  end

  it 'keeps the full method together and links blocks and rationales both ways' do
    identity = @artifacts.draft('v1.0', ReviewHtmlSpecFixtures::DRAFT)
    html, error, status = run_cli('v1.0', identity.fetch('sha256'))
    expect(status).to be_success, error
    expect(html).to include('<h2>Purpose</h2>', 'Read a', '<h2>Critical Invariants</h2>', 'Preserve the first result.')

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
    html, error, status = run_cli('v1.0', identity.fetch('sha256'))
    expect(status).to be_success, error
    expect(html).to start_with('<!doctype html>')
    expect(html).to include('charset="utf-8"', '<style>', '&lt;script&gt;', '&lt;img src=', '![remote]',
                            '[external](https://example.test/page)')
    expect(html).not_to match(/<(script|img|iframe|link|form)\b/i)
    expect(html.scan(/href="([^"]+)"/).flatten).to all(start_with('#'))
  end

  it 'only reads artifacts and puts nothing on stdout when a saved version and digest do not match' do
    first = @artifacts.draft('v1.0', ReviewHtmlSpecFixtures::DRAFT)
    second = @artifacts.draft('v2.0', ReviewHtmlSpecFixtures::DRAFT.sub('Refund <review>', 'Revised refund'))
    @artifacts.review('v2.0')
    before = [@artifacts.status, slice_files]

    expect(run_cli('v2.0', second.fetch('sha256')).last).to be_success
    html, error, status = run_cli('v2.0', first.fetch('sha256'))
    expect(status).not_to be_success
    expect(html).to be_empty
    expect(error).to include('SHA-256')
    expect([@artifacts.status, slice_files]).to eq(before)
  end

  it 'preserves text review for older drafts without blocks and reports index errors' do
    identity = @artifacts.draft('v1.0', ReviewHtmlSpecFixtures::DRAFT.gsub(/.*BLOCK-00[12].*\n/, ''))
    review = @artifacts.review('v1.0')
    before = [@artifacts.status, slice_files]

    html, error, status = run_cli('v1.0', identity.fetch('sha256'))
    expect(status).not_to be_success
    expect(html).to be_empty
    expect(error).to include('No indexable Logical Blocks')
    expect(@artifacts.review('v1.0')).to eq(review)
    expect([@artifacts.status, slice_files]).to eq(before)
  end

  it 'stops before rendering when a published historical draft is corrupted' do
    identity = @artifacts.draft('v1.0', ReviewHtmlSpecFixtures::DRAFT)
    @artifacts.review('v1.0')
    File.write(File.join(@artifacts.store.root, identity.fetch('path')),
               ReviewHtmlSpecFixtures::DRAFT.sub('Purpose', 'Changed'))
    before = slice_files

    html, error, status = run_cli('v1.0', identity.fetch('sha256'))
    expect(status).not_to be_success
    expect(html).to be_empty
    expect(error).to include('Integrity error', 'SHA-256')
    expect(slice_files).to eq(before)
  end
end
