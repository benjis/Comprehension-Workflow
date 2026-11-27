# frozen_string_literal: true

require 'open3'
require 'rbconfig'
require 'tmpdir'
require_relative '../lib/comprehension_workflow/artifacts'

RSpec.describe ComprehensionWorkflow::FocusContext do
  let(:artifacts) { ComprehensionWorkflow::Artifacts.new(@project, 'focus-targets') }
  let(:error) { ComprehensionWorkflow::ArtifactError }
  let(:fixture) { File.read(File.join(__dir__, 'fixtures/design_recommendations/account-email-migration.md')) }

  around do |example|
    Dir.mktmpdir('focus-targets') do |project|
      @project = project
      example.run
    end
  end

  before do
    artifacts.create('slice_id' => 'focus-targets', 'title' => 'Typed Focus', 'goal' => 'Select explanation depth',
                     'scope' => 'Focus context', 'created_at' => '2026-11-26T00:00:00Z')
    @design = artifacts.draft('v1.0', focus_draft)
    @index = artifacts.design_index('v1.0', @design.fetch('sha256'))
  end

  def focus_draft
    fixture.sub('Decide account migration eligibility | Rationale RATIONALE-002',
                'Decide account migration eligibility | Rationale RATIONALE-001, RATIONALE-002')
           .sub('Validate the destination contact | Rationale —',
                'Validate the destination contact | Rationale RATIONALE-003')
           .sub('## Structured Behavioral Pseudocode', <<~MARKDOWN.chomp)
             ### RATIONALE-003 · Validate destination addresses

             The destination must receive contact emails.

             ### RATIONALE-004 · Explain the rollout separately

             The rollout rationale has no linked method in this design.

             ## Structured Behavioral Pseudocode
           MARKDOWN
  end

  def line(id)
    @index.fetch('blocks').find { |block| block.fetch('id') == id }.dig('range', 'start_line')
  end

  def assessment(id, category, reason)
    { 'assessments' => [{ 'category' => category, 'line' => line(id), 'reason' => reason }] }
  end

  def question(id, reason)
    { 'needs_context' => [{ 'line' => line(id), 'reason' => reason }] }
  end

  def payload
    {
      'design' => @design,
      'blocks' => {
        'BLOCK-001' => assessment('BLOCK-001', 'public_interface', 'Check the profile input.'),
        'BLOCK-002' => assessment('BLOCK-002', 'business_logic', 'Migration has an eligibility rule.'),
        'BLOCK-003' => question('BLOCK-003', 'Who checks the destination?')
      }
    }
  end

  def target(context, id)
    context.to_h.fetch('targets').find { |entry| entry.fetch('target_id') == id }
  end

  def effective(result, id)
    result.fetch('effective_focus').find { |entry| entry.fetch('target_id') == id }
  end

  def override(type, id, level)
    { 'target_type' => type, 'target_id' => id, 'level' => level }
  end

  def selection(context, *overrides)
    context.to_h.slice('design', 'policy_sha256', 'basis_sha256').merge('overrides' => overrides)
  end

  def review_context(input = payload)
    artifacts.review('v1.0')
    artifacts.focus_context(input)
  end

  it 'keeps existing B3 recommendations and derives the deepest linked recommendation in index order' do
    input = payload
    input['blocks']['BLOCK-002'].merge!(question('BLOCK-002', 'Who can approve an exception?'))
    context = review_context(input)
    blocks = artifacts.design_recommendations(input).fetch('blocks')

    expect(context.to_h.fetch('targets').map { |item| item.fetch('target_id') }).to eq(
      %w[BLOCK-001 BLOCK-002 BLOCK-003 RATIONALE-001 RATIONALE-002 RATIONALE-003 RATIONALE-004]
    )
    b3 = blocks[1]
    expect(target(context, 'BLOCK-002')).to include(
      'target_type' => 'logical_block',
      'recommendation' => b3.slice('level', 'assessments').merge('source' => 'b3'),
      'needs_context' => b3.fetch('needs_context')
    )
    rationale = target(context, 'RATIONALE-001')
    expect(rationale).to include(
      'target_type' => 'design_rationale',
      'recommendation' => { 'level' => 'walkthrough', 'source' => 'linked_blocks', 'coverage' => 'complete' },
      'unresolved_block_ids' => []
    )
    expect(rationale.fetch('linked_block_levels')).to eq(
      [{ 'block_id' => 'BLOCK-001', 'level' => 'summary' }, { 'block_id' => 'BLOCK-002', 'level' => 'walkthrough' }]
    )
    expect(rationale.fetch('needs_context')).to eq(
      [b3.fetch('needs_context').first.merge('block_id' => 'BLOCK-002')]
    )
  end

  it 'keeps a partial recommendation alongside the unresolved linked Block and its questions' do
    input = payload
    input['blocks']['BLOCK-001'] = question('BLOCK-001', 'Who checks the profile?')
    context = review_context(input)
    rationale = target(context, 'RATIONALE-001')

    expect(rationale).to include(
      'recommendation' => { 'level' => 'walkthrough', 'source' => 'linked_blocks', 'coverage' => 'partial' },
      'unresolved_block_ids' => ['BLOCK-001']
    )
    expect(rationale.fetch('linked_block_levels').first).to eq('block_id' => 'BLOCK-001', 'level' => nil)
    expect(rationale.fetch('needs_context')).to eq(
      [{ 'block_id' => 'BLOCK-001', 'line' => line('BLOCK-001'), 'reason' => 'Who checks the profile?' }]
    )
  end

  it 'distinguishes unlinked and unrated Rationales from a valid None recommendation' do
    input = payload
    input['blocks']['BLOCK-001'] = assessment('BLOCK-001', 'defensive_programming', 'Validate a routine parameter.')
    input['blocks']['BLOCK-002'] = assessment('BLOCK-002', 'defensive_programming', 'Validate a routine parameter.')
    context = review_context(input)
    expect(target(context, 'RATIONALE-003')).to include(
      'recommendation' => nil, 'unavailable_reason' => 'no_usable_block_recommendations'
    )
    expect(target(context, 'RATIONALE-004')).to include('recommendation' => nil, 'unavailable_reason' => 'unlinked')
    expect(effective(context.resolve, 'RATIONALE-003')).to include('level' => nil, 'source' => 'unselected')
    expect(effective(context.resolve, 'RATIONALE-001')).to include(
      'level' => 'agent_managed', 'source' => 'recommendation'
    )
  end

  it 'resolves independent typed overrides canonically without changing questions or approval' do
    context = review_context
    before = context.to_h
    status = artifacts.status
    block = override('logical_block', 'BLOCK-002', 'agent_managed')
    rationale = override('design_rationale', 'RATIONALE-004', 'summary')
    equal = override('logical_block', 'BLOCK-001', 'summary')
    result = context.resolve(selection(context, rationale, equal, block))

    expect(result.fetch('overrides')).to eq([block, rationale])
    expect(effective(result, 'BLOCK-002')).to eq(block.merge('source' => 'human_override'))
    expect(effective(result, 'RATIONALE-001')).to include('level' => 'walkthrough', 'source' => 'recommendation')
    expect(effective(result, 'RATIONALE-004')).to eq(rationale.merge('source' => 'human_override'))
    expect(effective(result, 'BLOCK-001')).to eq(equal.merge('source' => 'recommendation'))
    expect(context.to_h).to eq(before)
    expect(artifacts.status).to eq(status)
    expect(artifacts.store).not_to be_exist('versions/v1.0/decision.json')
  end

  it 'rejects malformed, duplicate, unknown and wrong-kind overrides' do
    context = review_context
    valid = override('logical_block', 'BLOCK-001', 'summary')
    wrong_targets = [
      override('logical_block', 'RATIONALE-001', 'summary'),
      override('other', 'BLOCK-001', 'summary'),
      override('design_rationale', 'RATIONALE-999', 'summary')
    ]
    wrong_targets.each do |wrong|
      expect { context.resolve(selection(context, wrong)) }.to raise_error(error, /Unknown Focus Target/)
    end
    expect { context.resolve(selection(context, valid, valid)) }.to raise_error(error, /Duplicate Focus Target/)
    expect { context.resolve(selection(context, valid.merge('level' => nil))) }.to raise_error(error, /level:/)
    expect { context.resolve(selection(context, valid.merge('approval' => true))) }
      .to raise_error(error, /Focus override/)
  end

  it 'hashes the canonical evidence basis and keeps the frozen Policy when the project configuration changes' do
    input = payload
    context = review_context(input)
    basis = context.to_h
    reversed = { 'blocks' => input.fetch('blocks').to_a.reverse.to_h, 'design' => @design.to_a.reverse.to_h }
    expect(artifacts.focus_context(reversed).to_h).to eq(basis)
    File.write(File.join(@project, '.comprehension-workflow/comprehension-policy.yml'), <<~YAML)
      version: 1
      categories:
        business_logic: {level: agent_managed}
    YAML
    expect(artifacts.focus_context(input).to_h).to eq(basis)
    copy = context.to_h
    copy.fetch('targets').clear
    expect(context.to_h).to eq(basis)
    digest = ComprehensionWorkflow::PolicySnapshot.digest(basis.except('basis_sha256'))
    expect(basis.fetch('basis_sha256')).to eq(digest)
  end

  it 'rejects stale bases with both digests and preserves the original selection' do
    first = review_context
    changed_input = payload
    changed_input['blocks']['BLOCK-003'] = question('BLOCK-003', 'Which team checks the destination?')
    current = artifacts.focus_context(changed_input)
    old = selection(first, override('design_rationale', 'RATIONALE-001', 'summary'))
    original = JSON.generate(old)

    expect { current.resolve(old) }.to raise_error(ComprehensionWorkflow::StaleFocusBasis) do |exception|
      expect(exception.selected_basis_sha256).to eq(first.to_h.fetch('basis_sha256'))
      expect(exception.current_basis_sha256).to eq(current.to_h.fetch('basis_sha256'))
      expect(exception.selected_basis_sha256).not_to eq(exception.current_basis_sha256)
    end
    expect(JSON.generate(old)).to eq(original)
    expect(first.resolve(old).fetch('overrides')).to eq(old.fetch('overrides'))
  end

  it 'rejects Design and Policy mismatches and malformed basis digests' do
    context = review_context
    valid = selection(context)
    expect { context.resolve(valid.merge('design' => @design.merge('version' => 'v2.0'))) }
      .to raise_error(error, /Design Identity/)
    expect { context.resolve(valid.merge('policy_sha256' => '0' * 64)) }.to raise_error(error, /Policy Snapshot/)
    expect { context.resolve(valid.merge('basis_sha256' => 1)) }.to raise_error(error, /basis_sha256/)
    expect { context.resolve(valid.merge('basis_sha256' => 'foo')) }.to raise_error(error, /basis_sha256/)
    expect { artifacts.focus_context(payload.merge('design' => @design.merge('path' => 'untrusted.md'))) }
      .to raise_error(error, /design identity/i)
  end

  it 'leaves legacy reviews available to B3 and C1 without creating a typed basis from live Policy' do
    review = { 'design' => @design, 'prepared_at' => '2026-11-26T00:00:00Z' }
    File.write(artifacts.store.path('versions/v1.0/review.json'), JSON.generate(review))

    expect(artifacts.design_recommendations(payload).fetch('blocks').length).to eq(3)
    expect(artifacts.review_html(*@design.values_at('version', 'sha256'))).to include('<!doctype html>')
    expect { artifacts.focus_context(payload) }.to raise_error(error, /requires a frozen Policy Snapshot/)
    expect(artifacts.store).not_to be_exist('versions/v1.0/policy-snapshot.json')
  end

  it 'prints the same checked read-only context through the CLI' do
    context = review_context
    cli = File.expand_path('../bin/comprehension-artifacts', __dir__)
    before = artifacts.status
    args = [RbConfig.ruby, cli, '--project', @project, '--slice', 'focus-targets', 'focus-context']

    output, stderr, status = Open3.capture3(*args, '-', stdin_data: JSON.generate(payload))
    expect(status).to be_success, stderr
    expect(JSON.parse(output)).to eq(context.to_h)
    invalid, error_output, failure = Open3.capture3(*args, '-', stdin_data: '{"design":{},"design":{},"blocks":{}}')
    expect(failure).not_to be_success
    expect(invalid).to be_empty
    expect(error_output).not_to be_empty
    expect(artifacts.status).to eq(before)
  end
end
