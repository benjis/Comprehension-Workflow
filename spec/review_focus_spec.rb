# frozen_string_literal: true

require 'json'
require 'open3'
require 'rbconfig'
require 'tmpdir'
require_relative '../lib/comprehension_workflow/artifacts'

module ReviewFocusSpecFixture
  ROOT = File.expand_path('..', __dir__)
  CLI = File.join(ROOT, 'bin/comprehension-artifacts')
  DRAFT = File.join(__dir__, 'fixtures/review_html/retry-review.md')
end

RSpec.describe 'review-html Focus' do
  around do |example|
    Dir.mktmpdir do |project|
      @project = project
      @artifacts = ComprehensionWorkflow::Artifacts.new(project, 'focus-review')
      @artifacts.create('slice_id' => 'focus-review', 'title' => 'Focus review', 'goal' => 'Read a policy design',
                        'scope' => 'Offline review', 'created_at' => '2026-11-26T10:00:00Z')
      @draft = @artifacts.draft('v1.0', File.read(ReviewFocusSpecFixture::DRAFT, encoding: 'UTF-8'))
      @review = @artifacts.review('v1.0')
      example.run
    end
  end

  def cli(command, *args, input: '')
    Open3.capture3(RbConfig.ruby, ReviewFocusSpecFixture::CLI, '--project', @project, '--slice', 'focus-review',
                   command, *args, stdin_data: input)
  end

  def render(*args, input: '')
    cli('review-html', *@draft.values_at('version', 'sha256'), *args, input: input)
  end

  def assessments
    index = @artifacts.design_index(*@draft.values_at('version', 'sha256'))
    blocks = index.fetch('blocks').to_h do |block|
      line = block.dig('range', 'start_line')
      [block.fetch('id'), { 'needs_context' => [{ 'line' => line, 'reason' => 'Who retries?' },
                                                { 'line' => line + 1, 'reason' => 'Which copy?' }] }]
    end
    first = blocks.fetch('BLOCK-001')
    first['assessments'] = [{ 'category' => 'architecture_boundary',
                              'line' => first['needs_context'][0]['line'], 'reason' => '<img> owns the lock' }]
    { 'design' => @draft, 'blocks' => blocks }
  end

  it 'keeps the two argument C1 path and accepts B3 input from file or stdin' do
    plain, error, status = render
    expect(status).to be_success, error
    expect(plain).not_to include('focus-trigger', '<script')
    payload = JSON.generate(assessments)
    path = File.join(@project, 'assessments.json')
    File.write(path, payload)
    from_file, error, status = render(path)
    expect(status).to be_success, error
    from_stdin, error, status = render('-', input: payload)
    expect(status).to be_success, error
    expect(from_stdin).to eq(from_file)
    expect(from_file).to include('focus-trigger')
  end

  it 'rejects mismatched or invalid assessments and a reviewed design with a decision' do
    original = @artifacts.status
    invalid_inputs = [
      assessments.merge('design' => @draft.merge('slice_id' => 'other')),
      assessments.merge('blocks' => {}),
      'null',
      '{"blocks":{},"blocks":{}}'
    ]
    invalid_inputs.each do |input|
      json = input.is_a?(String) ? input : JSON.generate(input)
      html, error, status = render('-', input: json)
      expect(status).not_to be_success
      expect(html).to be_empty
      expect(error).not_to be_empty
    end
    expect(@artifacts.status).to eq(original)

    @artifacts.decision('v1.0', @draft.fetch('sha256'), 'approve',
                        'human_response' => 'Approve', 'policy_sha256' => @review.dig('policy_snapshot', 'sha256'))
    approved = @artifacts.status
    html, error, status = render('-', input: JSON.generate(assessments))
    expect(status).not_to be_success
    expect(html).to be_empty
    expect(error).to match(/pending|waiting|decision/i)
    expect(@artifacts.status).to eq(approved)
    expect(render.last).to be_success
  end

  it 'renders B3 evidence, all questions, and one in-body button per block without changing pseudocode' do
    payload = assessments
    result = @artifacts.design_recommendations(payload)
    before = @artifacts.status
    html, error, status = render('-', input: JSON.generate(payload))
    expect(status).to be_success, error
    expect(@artifacts.status).to eq(before)
    first = result.fetch('blocks').first
    expect(html).to include(first.fetch('level'), first.fetch('assessments').first.fetch('category'),
                            '&lt;img&gt; owns the lock', 'Who retries?', 'Which copy?', 'needs_context')
    expect(html).not_to include('<img>', '<form', 'type="submit"')
    nav = html.match(%r{<nav\b.*?</nav>}m)[0]
    expect(nav).not_to include('<button', '<select')
    raw = html.scan(%r{<pre><code>(.*?)</code></pre>}m).flatten
    expect(raw.grep(/focus-trigger/).length).to eq(3)
    expect(raw.map { |code| code.gsub(/<[^>]+>/, '') }).to eq(
      render.first.scan(%r{<pre><code>(.*?)</code></pre>}m).flatten.map { |code| code.gsub(/<[^>]+>/, '') }
    )
  end

  it 'explains where to choose a level and exposes a message until the Focus script runs' do
    html, error, status = render('-', input: JSON.generate(assessments))
    expect(status).to be_success, error
    expect(html).to include(%(href="#BLOCK-001">Go to first Block</a>))
    expect(html).to include('Click a highlighted Block ID in the pseudocode')
    expect(html).to include('id="focus-script-unavailable"', 'requires JavaScript')
    expect(html).not_to include('id="focus-script-unavailable" hidden')
    expect(render.first).not_to include('Go to first Block', 'focus-script-unavailable')
  end
end
