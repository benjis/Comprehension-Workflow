# frozen_string_literal: true

require 'digest'
require_relative 'support/prepare_typed_focus_review'

RSpec.describe 'focus-review-html' do
  around do |example|
    Dir.mktmpdir do |project|
      @project = project
      @artifacts, @design = PrepareTypedFocusReview.prepare(project)
      @input = PrepareTypedFocusReview.assessment_input(@artifacts, @design)
      example.run
    end
  end

  def render
    @artifacts.focus_review_html(*@design.values_at('version', 'sha256'), @input)
  end

  def store_files
    Dir.glob('**/*', File::FNM_DOTMATCH, base: @artifacts.store.root).sort.to_h do |path|
      absolute = File.join(@artifacts.store.root, path)
      [path, File.file?(absolute) ? File.binread(absolute) : :directory]
    end
  end

  def cli(*args)
    Open3.capture3(RbConfig.ruby, PrepareTypedFocusReview::CLI, '--project', @project, '--slice',
                   PrepareTypedFocusReview::SLICE, 'focus-review-html', *args, stdin_data: JSON.generate(@input))
  end

  it 'uses the checked typed Context and leaves the review records unchanged' do
    before = [@artifacts.status, store_files]
    html = render
    context = @artifacts.focus_context(@input).to_h
    encoded = html.match(/data-focus-identity="([^"]+)"/)[1]
    identity = JSON.parse(CGI.unescapeHTML(encoded))
    expect(identity).to eq(context.slice('design', 'policy_sha256', 'basis_sha256'))
    expect(html.scan(/data-target-type="([^"]+)"/).flatten.tally).to eq('logical_block' => 4, 'design_rationale' => 3)
    expect([@artifacts.status, store_files]).to eq(before)
  end

  it 'keeps all original method text and Rationale anchors with controls outside code' do
    html = render
    original = @artifacts.store.read_design('v2.0').last
    expected = original.scan(/^```text\n(.*?)\n```$/m).flatten
    actual = html.scan(%r{<pre[^>]*><code>(.*?)</code></pre>}m).flatten
    expect(actual.map { |code| CGI.unescapeHTML(code.gsub(/<[^>]+>/, '')) }).to eq(expected)
    expect(actual.join).not_to include('<select', '<button')
    expect(actual.last).to include('id="BLOCK-003"', 'href="#RATIONALE-002"')
    expect(html).to include('id="focus-BLOCK-003"', 'id="focus-RATIONALE-002"', 'id="RATIONALE-002"',
                            'href="#BLOCK-003"', '<summary>Design Details</summary>')
  end

  it 'shows B3 defaults, independent Rationale selectors and partial and missing recommendations' do
    html = render
    expect(html).to include('data-evidence-for="RATIONALE-003"', 'Partial recommendation · 2 open questions',
                            'Partial coverage', 'Blocks without a recommendation: BLOCK-002')
    expect(html).to include('Who updates an evidence reference after a file moves?', 'Linked Logical Blocks')
    missing = html.match(%r{<select id="focus-BLOCK-002".*?</select>}m)[0]
    expect(missing).to include('<option value="" selected>Unselected</option>', '<option value="agent_managed">None')
    advised = html.match(%r{<select id="focus-RATIONALE-003".*?</select>}m)[0]
    expect(advised).not_to include('Unselected', 'Policy Default', 'Agent Managed')
    expect(advised).to include('<option value="summary" selected>Summary')
  end

  it 'escapes assessment text and authorizes only the exact local script' do
    @input.fetch('blocks').fetch('BLOCK-002').fetch('needs_context').first['reason'] = '<img src="https://evil.test/x">'
    html = render
    script = html.match(%r{<script>(.*?)</script>}m)[1]
    expect(html).to include("script-src 'sha256-#{Digest::SHA256.base64digest(script)}'", "default-src 'none'",
                            '&lt;img src=', 'https://evil.test/x')
    expect(html).not_to include('<img src=', '<form', '<script src=', '<link')
  end

  it 'keeps the C1 and legacy C2 entries and checks the typed CLI identity before rendering' do
    version, sha = @design.values_at('version', 'sha256')
    plain = @artifacts.review_html(version, sha)
    legacy = @artifacts.review_html(version, sha, @input)
    expect(plain).not_to include('<script', 'data-focus-identity')
    expect(legacy).to include('focus-trigger')
    expect(legacy).not_to include('data-focus-identity')

    good, stderr, status = cli(version, sha, '-')
    expect(status).to be_success, stderr
    expect(good).to eq(render)
    output, errors, rejected = cli(version, '0' * 64, '-')
    expect(rejected).not_to be_success
    expect(output).to be_empty
    expect(errors).to include('SHA-256')
  end

  it 'rejects a typed request after a decision and preserves the saved decision' do
    version, sha = @design.values_at('version', 'sha256')
    policy = @artifacts.policy_for_design(version, sha).fetch('policy_sha256')
    record = @artifacts.decision(version, sha, 'approve', 'human_response' => 'Approve', 'policy_sha256' => policy)
    expect { render }.to raise_error(ComprehensionWorkflow::ArtifactError, /pending a decision/)
    expect(@artifacts.store.record('versions/v2.0/decision.json')).to eq(record)
  end
end
