# frozen_string_literal: true

require 'open3'
require 'rbconfig'
require 'tmpdir'
require_relative '../lib/comprehension_workflow/artifacts'
require_relative '../lib/comprehension_workflow/focus_exchange'
require_relative 'support/prepare_typed_focus_review'

RSpec.describe ComprehensionWorkflow::FocusExchange do
  let(:artifacts) { ComprehensionWorkflow::Artifacts.new(@project, 'focus-exchange') }
  let(:exchange) { described_class.new(artifacts) }
  let(:error) { ComprehensionWorkflow::ArtifactError }
  let(:store) { artifacts.store }
  let(:base) { 'versions/v1.0' }
  let(:draft_args) { @design.values_at('version', 'sha256') }
  let(:input) { PrepareTypedFocusReview.assessment_input(artifacts, @design) }

  around do |example|
    Dir.mktmpdir do |project|
      @project = project
      example.run
    end
  end

  before do
    fixture = File.read(File.join(__dir__, 'fixtures/typed_review_focus/checked_review.md'))
    artifacts.create('slice_id' => 'focus-exchange', 'title' => 'Focus Exchange', 'goal' => 'Select Focus',
                     'scope' => 'Offline exchange', 'created_at' => '2026-11-26T00:00:00Z')
    @design = artifacts.draft('v1.0', fixture)
    @review = artifacts.review('v1.0')
  end

  def prepare
    exchange.prepare(*draft_args, input)
  end

  def selected(*overrides)
    identities = artifacts.focus_context(input).to_h.slice('design', 'policy_sha256', 'basis_sha256')
    identities.merge('schema_version' => 1, 'overrides' => overrides)
  end

  def choose(id, level, type: 'logical_block')
    { 'target_type' => type, 'target_id' => id, 'level' => level }
  end

  def focus_for(result, id)
    result.fetch('effective_focus').find { |item| item['target_id'] == id }
  end

  def cli(*args)
    Open3.capture3(RbConfig.ruby, PrepareTypedFocusReview::CLI,
                   '--project', @project, '--slice', 'focus-exchange', *args)
  end

  def save_input(name, record)
    File.join(@project, name).tap { |path| File.write(path, JSON.generate(record)) }
  end

  it 'prepares a checked basis and renders from the same persisted record without replacing the active one' do
    expect(exchange.read(*draft_args)).to include('state' => 'no_selection', 'active_basis' => nil)
    html = prepare
    expect(html).not_to include('id="submit-review"')
    expect(exchange.render(*draft_args)).to eq(html)
    expect(prepare).to eq(html)
    expect(store.numbered("#{base}/focus-bases")).to eq(["#{base}/focus-bases/1.json"])
    expect(store.record("#{base}/focus-bases/1.json")['assessments']).to eq(input)
    expect { artifacts.focus_review_html(*draft_args, input) }.to raise_error(error, /Render the prepared/)
    expect(exchange.read(*draft_args)).to include('state' => 'no_selection', 'effective_focus' => nil)
    expect { artifacts.write("#{base}/focus-bases/2.json", {}) }.to raise_error(error, /dedicated/)
  end

  it 'distinguishes importing no overrides from no selection at all' do
    prepare
    first = exchange.import(selected)
    expect(first.dig('record', 'overrides')).to eq([])
    read = exchange.read(*draft_args)
    expect(read).to include('state' => 'empty_overrides', 'selection' => first)
    expect(focus_for(read, 'BLOCK-002')).to include('level' => nil, 'source' => 'unselected')
    expect(focus_for(read, 'BLOCK-001')).to include('level' => 'summary', 'source' => 'recommendation')
  end

  it 'canonicalizes independent overrides and compares replacement digests under the same Basis' do
    prepare
    a = choose('BLOCK-001', 'walkthrough')
    b = choose('RATIONALE-003', 'agent_managed', type: 'design_rationale')
    first = exchange.import(selected(b, a))
    expect(first.dig('record', 'overrides')).to eq([a, b])
    expect(exchange.import(selected(a, b))).to eq(first)
    expect { exchange.import(selected(a)) }.to raise_error(error, /conflict; use --replace/)
    expect { exchange.import(selected(a, b), replace: '0' * 64) }.to raise_error(error, /Expected Selection digest/)
    old = store.read(first.fetch('path'))
    second = exchange.import(selected(a), replace: first.dig('record', 'selection_sha256'))
    expect(second.fetch('path')).to end_with('/2.json')
    expect(store.read(first.fetch('path'))).to eq(old)
    expect(exchange.read(*draft_args)).to include('state' => 'current', 'selection' => second)
    canonical = second.fetch('record').slice(*ComprehensionWorkflow::FocusRecords::EXCHANGE_FIELDS)
    expect(second.dig('record', 'selection_sha256')).to eq(ComprehensionWorkflow::PolicySnapshot.digest(canonical))
  end

  it 'rejects a stale exchange while keeping both basis records and selections intact' do
    prepare
    old_input = selected(choose('BLOCK-001', 'walkthrough'))
    accepted = exchange.import(old_input)
    old_digest = old_input.fetch('basis_sha256')
    changed = Marshal.load(Marshal.dump(input))
    changed['blocks']['BLOCK-002']['needs_context'].first['reason'] = 'Which backup supplies the reference?'
    exchange.prepare(*draft_args, changed)
    read = exchange.read(*draft_args)
    active_digest = read.dig('active_basis', 'basis_sha256')
    expect(read).to include('state' => 'stale', 'effective_focus' => nil, 'selection' => accepted)
    expect { exchange.import(old_input) }.to raise_error(ComprehensionWorkflow::StaleFocusBasis) do |e|
      expect(e.message).to include(old_digest, active_digest)
    end
    expect(store.numbered("#{base}/focus-bases").length).to eq(2)
    expect(store.numbered("#{base}/focus-selections").length).to eq(1)
    expect { prepare }.to raise_error(error, /inactive/)
    fresh = old_input.merge('basis_sha256' => active_digest, 'overrides' => [])
    expect(exchange.import(fresh).fetch('path')).to end_with('/2.json')
    expect(exchange.read(*draft_args)).to include('state' => 'empty_overrides')
  end

  it 'rejects unknown, duplicate, malformed and mismatched exchanges before writing' do
    prepare
    valid = selected(choose('BLOCK-002', 'agent_managed'))
    invalid = [
      valid.except('schema_version'), valid.merge('version' => 1), valid.merge('schema_version' => 2),
      valid.merge('design' => @design.merge('slice_id' => 'different')),
      valid.merge('policy_sha256' => '0' * 64),
      selected(choose('BLOCK-002', 'unset')),
      selected(choose('RATIONALE-001', 'summary')),
      selected(choose('BLOCK-002', 'summary'), choose('BLOCK-002', 'walkthrough'))
    ]
    invalid.each { |payload| expect { exchange.import(payload) }.to raise_error(error) }
    expect(store.numbered("#{base}/focus-selections")).to be_empty
  end

  it 'keeps clarifications and approval independent and supports readonly querying after approval' do
    clarification = "#{base}/clarifications/1.json"
    artifacts.write(clarification, 'design' => @design, 'question' => 'Who checks the evidence?',
                                   'answer' => 'Clarify separately.', 'recorded_at' => '2026-11-26T00:00:00Z')
    original = store.read(clarification)
    prepare
    payload = selected(choose('BLOCK-002', 'agent_managed'))
    imported = exchange.import(payload)
    expect(store.read(clarification)).to eq(original)
    expect(store).not_to be_exist("#{base}/decision.json")
    policy = @review.dig('policy_snapshot', 'sha256')
    decision = artifacts.decision(*draft_args, 'approve', 'human_response' => 'Approve', 'policy_sha256' => policy)

    expect(exchange.read(*draft_args)).to include('state' => 'current', 'selection' => imported)
    expect { prepare }.to raise_error(error, /pending a decision/)
    expect { exchange.import(payload) }.to raise_error(error, /pending a decision/)
    expect(store.record("#{base}/decision.json")).to eq(decision)
    expect(store.read(clarification)).to eq(original)
  end

  it 'rejects writes on an older design version even when it has a prepared Basis' do
    prepare
    payload = selected
    revised = "#{store.read("#{base}/draft.md")}\nRevision.\n"
    artifacts.draft('v2.0', revised)
    artifacts.review('v2.0')
    expect { exchange.import(payload) }.to raise_error(error, /current design/)
    expect(exchange.read(*draft_args)).to include('state' => 'no_selection')
  end

  it 'detects missing or tampered prepared records through existing integrity checks' do
    prepare
    accepted = exchange.import(selected)
    path = store.path(accepted.fetch('path'))
    bytes = File.binread(path)
    File.write(path, JSON.generate(accepted.fetch('record').merge('selection_sha256' => '0' * 64)))
    expect { exchange.read(*draft_args) }.to raise_error(error, /Selection digest does not match/)
    File.binwrite(path, bytes)
    File.unlink(path)
    expect { artifacts.status }.to raise_error(error, /restore the original record/)
  end

  it 'imports through the real CLI, rejects malformed and duplicate JSON and serializes concurrent replacements' do
    assessments = save_input('assessments.json', input)
    html, message, status = cli('prepare-focus-review', *draft_args, assessments)
    expect(status).to be_success, message
    expect(html).not_to include('id="submit-review"')
    expect(cli('focus-review-html', *draft_args).first).to eq(html)
    file = save_input('initial.json', selected)
    raw, message, status = cli('import-focus', file)
    expect(status).to be_success, message
    digest = JSON.parse(raw).dig('record', 'selection_sha256')

    invalid = File.join(@project, 'invalid.json')
    ['{"schema_version":1,', '{"schema_version":1,"schema_version":1}'].each do |json|
      File.write(invalid, json)
      output, stderr, rejected = cli('import-focus', invalid)
      expect(rejected).not_to be_success
      expect(output).to be_empty
      expect(stderr).not_to be_empty
    end

    choices = %w[walkthrough agent_managed].map do |level|
      save_input("#{level}.json", selected(choose('BLOCK-001', level)))
    end
    imports = choices.map { |candidate| Thread.new { cli('import-focus', candidate, '--replace', digest) } }
    results = imports.map(&:value)
    expect(results.count { |_, _, exit_status| exit_status.success? }).to eq(1)
    rejected = results.reject { |_, _, exit_status| exit_status.success? }.first
    expect(rejected[1]).to include('Expected Selection digest')
    status_output, message, status = cli('focus-selection', *draft_args)
    expect(status).to be_success, message
    expect(JSON.parse(status_output).dig('selection', 'path')).to end_with('/2.json')
  end
end
