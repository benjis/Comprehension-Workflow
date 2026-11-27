# frozen_string_literal: true

require 'fileutils'
require 'open3'
require 'rbconfig'
require 'tmpdir'
require_relative '../lib/comprehension_workflow/artifacts'

RSpec.describe 'Design recommendations' do
  let(:artifacts) { ComprehensionWorkflow::Artifacts.new(@project, 'email-migration') }
  let(:error) { ComprehensionWorkflow::ArtifactError }
  let(:fixture) { File.read(File.join(__dir__, 'fixtures/design_recommendations/account-email-migration.md')) }
  let(:policy_path) { File.join(@project, '.comprehension-workflow/comprehension-policy.yml') }

  around do |example|
    Dir.mktmpdir('design-recommendations') do |project|
      @project = project
      example.run
    end
  end

  before do
    artifacts.create('slice_id' => 'email-migration', 'title' => 'Email migration', 'goal' => 'Explain validation',
                     'scope' => 'Email checks and account migration', 'created_at' => '2026-11-26T00:00:00Z')
    @design = artifacts.draft('v1.0', fixture)
    @index = artifacts.design_index('v1.0', @design.fetch('sha256'))
  end

  def line(id, offset = 0)
    @index.fetch('blocks').find { |block| block.fetch('id') == id }.fetch('range').fetch('start_line') + offset
  end

  def assessment(id, category, reason, offset: 0, examples: nil)
    entry = { 'category' => category, 'line' => line(id, offset), 'reason' => reason }
    entry['example_ids'] = examples if examples
    entry
  end

  def question(id, reason, offset = 0)
    { 'line' => line(id, offset), 'reason' => reason }
  end

  def payload
    {
      'design' => @design.dup,
      'blocks' => {
        'BLOCK-001' => {
          'assessments' => [assessment('BLOCK-001', 'schema_constraints',
                                       'Only profile persistence depends on format.')]
        },
        'BLOCK-002' => {
          'assessments' => [assessment('BLOCK-002', 'business_logic', 'Invalid email prevents migration.', offset: 1)],
          'needs_context' => [
            question('BLOCK-002', 'Who can approve a manual migration exception?', 2),
            question('BLOCK-002', 'Who receives the notification?', 3)
          ]
        },
        'BLOCK-003' => { 'needs_context' => [question('BLOCK-003', 'Does failure reject the move or only warn?')] }
      }
    }
  end

  def run_query(input = payload)
    artifacts.review('v1.0')
    artifacts.design_recommendations(input)
  end

  def result_for(result, id)
    result.fetch('blocks').find { |block| block.fetch('block_id') == id }
  end

  def cli(*args, bytes: '')
    executable = File.expand_path('../bin/comprehension-artifacts', __dir__)
    Open3.capture3(RbConfig.ruby, executable, '--project', @project, '--slice', 'email-migration',
                   'design-recommendations', *args, stdin_data: bytes, chdir: @project)
  end

  it 'checks the complete identity of the saved design' do
    expect(run_query.fetch('design')).to eq(@design)
    %w[slice_id version path sha256].zip(['other', 'v9.0', 'other.md', '0' * 64]).each do |field, value|
      input = payload
      input.fetch('design')[field] = value
      expect { run_query(input) }.to raise_error(error)
    end
    input = payload
    input['design'].delete('path')
    expect { run_query(input) }.to raise_error(error, /design.*path/i)
    expect { run_query(payload.merge('extra' => true)) }.to raise_error(error, /extra/i)
  end

  it 'reports project policy errors with the original configuration location' do
    File.write(policy_path, "version: 1\ncategories: null\n")
    expect { run_query }.to raise_error(error, /#{Regexp.escape(policy_path)}.*categories/)
  end

  it 'requires all and only indexed blocks and returns them in design order' do
    input = payload
    input['blocks'] = input.fetch('blocks').to_a.reverse.to_h
    expect(run_query(input).fetch('blocks').map { |block| block.fetch('block_id') }).to eq(
      %w[BLOCK-001 BLOCK-002 BLOCK-003]
    )
    input['blocks'].delete('BLOCK-003')
    expect { run_query(input) }.to raise_error(error, /BLOCK-003/)
    input = payload
    input.fetch('blocks')['BLOCK-004'] = input.dig('blocks', 'BLOCK-003')
    expect { run_query(input) }.to raise_error(error, /BLOCK-004/)
  end

  it 'chooses the deepest example and category levels while retaining all evidence' do
    File.write(policy_path, <<~YAML)
      version: 1
      examples:
        routine_migration_check:
          language: Ruby
          framework: Rails
          behavior: Check contact email as one step in migration eligibility.
          reason: Migration can proceed only after the email check passes.
          category: business_logic
          level: agent_managed
        migration_rejection:
          language: Ruby
          framework: Rails
          behavior: Reject migration for invalid contact details.
          reason: Invalid inputs determine eligibility.
          category: business_logic
          level: summary
    YAML
    input = payload
    known = [
      assessment('BLOCK-002', 'business_logic', 'Eligibility determines the outcome.',
                 examples: %w[routine_migration_check migration_rejection]),
      assessment('BLOCK-002', 'security_authorization', 'Only authorized support can request an exception.', offset: 2)
    ]
    input['blocks']['BLOCK-002']['assessments'] = known
    result = result_for(run_query(input), 'BLOCK-002')

    expect(result.fetch('level')).to eq('walkthrough')
    expect(result.fetch('assessments')).to eq(
      known.zip(%w[summary walkthrough]).map { |data, level| data.merge('level' => level) }
    )
  end

  it 'changes only the assessment grounded in the project example' do
    File.write(policy_path, <<~YAML)
      version: 1
      examples:
        rails_model_validation:
          level: walkthrough
          reason: This email check determines whether an account can be migrated.
    YAML
    input = payload
    input['blocks']['BLOCK-002']['assessments'] = [
      assessment('BLOCK-002', 'schema_constraints', 'This format check determines migration eligibility.',
                 offset: 1, examples: ['rails_model_validation'])
    ]
    result = run_query(input)
    expect(result_for(result, 'BLOCK-001').fetch('level')).to eq('summary')
    expect(result_for(result, 'BLOCK-002').fetch('level')).to eq('walkthrough')
    expect(result_for(result, 'BLOCK-002').fetch('assessments').first.fetch('example_ids')).to eq(
      ['rails_model_validation']
    )
  end

  it 'returns each input combination and keeps every question alongside walkthrough' do
    input = payload
    result = run_query(input)
    ordinary = result_for(result, 'BLOCK-001')
    expect(ordinary).to include('status' => 'recommended', 'level' => 'summary')
    expect(ordinary).not_to have_key('needs_context')

    mixed = result_for(result, 'BLOCK-002')
    expect(mixed).to include('status' => 'recommended', 'level' => 'walkthrough')
    expect(mixed.fetch('assessments').first).to include('category' => 'business_logic', 'level' => 'walkthrough')
    expect(mixed.fetch('needs_context')).to eq(input.dig('blocks', 'BLOCK-002', 'needs_context'))

    awaiting = result_for(result, 'BLOCK-003')
    expect(awaiting).to include('status' => 'needs_context', 'level' => nil)
    expect(awaiting.fetch('needs_context')).to eq(input.dig('blocks', 'BLOCK-003', 'needs_context'))
    expect(awaiting).not_to have_key('assessments')
  end

  it 'rejects malformed lists, unknown fields, reasons and out-of-block lines' do
    evidence = payload.dig('blocks', 'BLOCK-002')
    [
      [{}, /BLOCK-002/],
      [evidence.merge('extra' => true), /extra/],
      [evidence.merge('assessments' => []), /assessments/],
      [evidence.merge('needs_context' => []), /needs_context/],
      [evidence.merge('needs_context' => evidence.fetch('needs_context').first), /needs_context/],
      [evidence.merge('needs_context' => [{ 'line' => line('BLOCK-002'), 'reason' => " \t" }]), /reason/],
      [evidence.merge('needs_context' => [{ 'line' => line('BLOCK-003'), 'reason' => 'Outside this block' }]), /line/],
      [evidence.merge('assessments' => [{ 'line' => line('BLOCK-002'), 'reason' => 'Missing category' }]), /category/]
    ].each do |block, diagnostic|
      input = payload
      input['blocks']['BLOCK-002'] = block
      expect { run_query(input) }.to raise_error(error, diagnostic)
    end

    input = payload
    input.dig('blocks', 'BLOCK-001', 'assessments').first['line'] = line('BLOCK-001').to_f
    expect { run_query(input) }.to raise_error(error, /line/)
  end

  it 'rejects unknown, mismatched and repeated policy references' do
    entry = payload.dig('blocks', 'BLOCK-002', 'assessments').first
    [
      [[entry.merge('category' => 'unknown')], /category/],
      [[entry.merge('example_ids' => ['unknown'])], /example/],
      [[entry.merge('example_ids' => ['rails_model_validation'])], /rails_model_validation/],
      [[entry.merge('example_ids' => %w[rails_refund_limit rails_refund_limit])], /example/],
      [[entry, entry.dup], /business_logic/]
    ].each do |assessments, diagnostic|
      input = payload
      input['blocks']['BLOCK-002']['assessments'] = assessments
      expect { run_query(input) }.to raise_error(error, diagnostic)
    end
  end

  it 'accepts file and stdin and emits no partial JSON on invalid input' do
    artifacts.review('v1.0')
    bytes = JSON.generate(payload)
    path = File.join(@project, 'input.json')
    File.write(path, bytes)
    [['-'], [], [path]].each do |args|
      stdout, stderr, status = cli(*args, bytes: bytes)
      expect(status).to be_success, stderr
      expect(JSON.parse(stdout)).to eq(run_query)
    end
    missing = payload
    missing.fetch('blocks').delete('BLOCK-003')
    bad = payload
    bad.dig('blocks', 'BLOCK-003', 'needs_context').first['line'] = line('BLOCK-001')
    duplicate = bytes.sub('"reason":', '"reason":"duplicate","reason":')
    [JSON.generate(missing), JSON.generate(bad), duplicate].zip([/BLOCK-003/, /line/, /duplicate/i]).each do |raw, hint|
      stdout, stderr, status = cli(bytes: raw)
      expect(status).not_to be_success
      expect(stdout).to be_empty
      expect(stderr).to match(hint)
    end
  end

  it 'keeps the recommendation query deterministic and read-only' do
    review = artifacts.review('v1.0')
    anchor = artifacts.store.root
    paths = Dir.glob('**/*', File::FNM_DOTMATCH, base: anchor).sort
    bytes = File.binread(File.join(anchor, 'versions/v1.0/draft.md'))
    state = artifacts.status

    expect(run_query).to eq(run_query)
    expect(artifacts.status).to eq(state)
    expect(artifacts.review('v1.0')).to eq(review)
    expect(Dir.glob('**/*', File::FNM_DOTMATCH, base: anchor).sort).to eq(paths)
    expect(File.binread(File.join(anchor, 'versions/v1.0/draft.md'))).to eq(bytes)
  end
end
