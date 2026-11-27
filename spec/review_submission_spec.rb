# frozen_string_literal: true

require 'tmpdir'
require_relative '../lib/comprehension_workflow/review_submission'

RSpec.describe ComprehensionWorkflow::ReviewSubmission do
  let(:artifacts) { ComprehensionWorkflow::Artifacts.new(@project, 'slugifier-focus-dogfood') }
  let(:exchange) { ComprehensionWorkflow::FocusExchange.new(artifacts) }
  let(:submission) { described_class.new(artifacts) }
  let(:error) { ComprehensionWorkflow::ArtifactError }
  let(:store) { artifacts.store }
  let(:base) { 'versions/v1.0' }
  let(:draft_args) { @design.values_at('version', 'sha256') }
  let(:valid) { { 'schema_version' => 1, 'design' => @design } }
  let(:approval) { valid.merge(@identity).merge('decision' => 'approve', 'overrides' => overrides) }
  let(:overrides) { [{ 'target_type' => 'design_rationale', 'target_id' => 'RATIONALE-001', 'level' => 'summary' }] }
  let(:clarification) { valid.merge('decision' => 'clarify', 'question' => 'Does café keep its e?') }
  let(:rejection) { valid.merge('decision' => 'reject', 'reason' => 'Preserve the original Unicode.') }

  around do |example|
    Dir.mktmpdir do |project|
      @project = project
      example.run
    end
  end

  before do
    fixture = File.join(__dir__, 'fixtures/slugifier_review')
    artifacts.create('slice_id' => 'slugifier-focus-dogfood', 'title' => 'Slugifier',
                     'goal' => 'Normalize input', 'scope' => 'Review fixture', 'created_at' => Time.now.utc.iso8601)
    @design = artifacts.draft('v1.0', File.read(File.join(fixture, 'draft.md')))
    artifacts.review('v1.0')
    @assessments = JSON.parse(File.read(File.join(fixture, 'assessments.json')))
    exchange.prepare(*draft_args, @assessments)
    exchange.render(*draft_args) { |identity| @identity = identity }
  end

  it 'commits Focus and approval, and reuses an identical decision without another selection' do
    result = submission.submit(approval)
    expect(result).to include('action' => 'approved')
    expect(exchange.read(*draft_args).dig('selection', 'record', 'overrides')).to eq(overrides)
    expect(artifacts.status).to include('action' => 'extract')
    expect(submission.submit(approval.to_a.reverse.to_h)).to eq(result)
    expect { submission.submit(rejection) }.to raise_error(error, /cannot be changed/)
    expect(store.numbered("#{base}/focus-selections").size).to eq(1)
  end

  it 'rejects incorrect digest and target input before publishing either record' do
    invalid = [
      approval.merge('policy_sha256' => '0' * 64),
      approval.merge('basis_sha256' => '0' * 64),
      approval.merge('design' => @design.merge('sha256' => '0' * 64)),
      approval.merge('overrides' => [overrides.first.merge('target_id' => 'RATIONALE-999')]),
      approval.merge('overrides' => overrides * 2),
      clarification.merge('overrides' => []),
      clarification.merge('question' => ' '),
      rejection.merge('reason' => '')
    ]
    invalid.each { |input| expect { submission.submit(input) }.to raise_error(error) }
    expect(store.numbered("#{base}/focus-selections")).to be_empty
    expect(store.numbered("#{base}/clarifications")).to be_empty
    expect(store.exist?("#{base}/decision.json")).to be(false)
  end

  it 'checks the active basis even if the displayed basis was valid when opened' do
    @assessments['blocks']['BLOCK-001']['assessments'].first['reason'] += ' Input types are part of this contract.'
    exchange.prepare(*draft_args, @assessments)
    expect { submission.submit(approval) }.to raise_error(error, /[Ss]tale/)
    expect(store.exist?("#{base}/decision.json")).to be(false)
  end

  it 'requires explicit replacement for differing Focus and preserves the old record' do
    first = exchange.import(approval.except('decision').merge('overrides' => []))
    expect { submission.submit(approval) }.to raise_error(error, /Focus Selection conflict/)
    expect { submission.submit(approval, replace: '0' * 64) }.to raise_error(error, /Expected Selection digest/)
    expect(store.exist?("#{base}/decision.json")).to be(false)
    submission.submit(approval, replace: first.dig('record', 'selection_sha256'))
    expect(store.record(first.fetch('path'))).to eq(first.fetch('record'))
    expect(store.numbered("#{base}/focus-selections").size).to eq(2)
  end

  it 'reuses a published Focus selection when the decision write is retried' do
    fail_decision = true
    allow(store).to receive(:save).and_wrap_original do |save, path, bytes, **options|
      raise IOError, 'simulated interruption' if fail_decision && path == "#{base}/decision.json"

      save.call(path, bytes, **options)
    end
    expect { submission.submit(approval) }.to raise_error(IOError, /simulated interruption/)
    expect(store.exist?("#{base}/decision.json")).to be(false)
    expect(exchange.read(*draft_args).dig('selection', 'record', 'overrides')).to eq(overrides)
    fail_decision = false
    expect(submission.submit(approval)).to include('action' => 'approved')
    expect(store.numbered("#{base}/focus-selections").size).to eq(1)
  end

  it 'records a clarification once and completes the same record with the actual answer' do
    result = submission.submit(clarification)
    expect(result).to include('action' => 'clarification_required')
    record = result.fetch('record')
    expect(record).to include('question' => clarification.fetch('question'))
    expect(record).not_to have_key('answer')
    expect(submission.submit(clarification)).to eq(result)
    expect(store.numbered("#{base}/focus-selections")).to be_empty
    answered = record.merge('answer' => 'Yes, the mark is removed after decomposition.')
    artifacts.write(result.fetch('path'), answered)
    expect(store.record(result.fetch('path'))).to eq(answered)
    expect { artifacts.write(result.fetch('path'), answered.merge('answer' => 'different')) }
      .to raise_error(error, /would be overwritten/)
    expect(artifacts.status).to include('phase' => 'design_review', 'action' => 'decide')
  end

  it 'records rejection without publishing or replacing Focus' do
    focus = exchange.import(approval.except('decision'))
    result = submission.submit(rejection)
    expect(result).to include('action' => 'rejected')
    expect(result.dig('record', 'reason')).to eq(rejection.fetch('reason'))
    expect(submission.submit(rejection)).to eq(result)
    expect(exchange.read(*draft_args)['selection']).to eq(focus)
  end
end
