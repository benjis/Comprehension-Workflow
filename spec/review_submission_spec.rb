# frozen_string_literal: true

require 'tmpdir'
require 'net/http'
require 'open3'
require 'timeout'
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

  def cli(*args, executable: File.expand_path('../bin/comprehension-artifacts', __dir__))
    [RbConfig.ruby, executable, '--project', @project, '--slice', store.slice_id, *args]
  end

  def resume_in_new_process
    output, status = Open3.capture2e(*cli('resume'))
    expect(status).to be_success, output
    JSON.parse(output)
  end

  def with_review(**options)
    # The agent's next invocation never consumes the server's stdout.
    Open3.popen3(*cli('serve-review', *draft_args, **options), chdir: @project) do |input, _lost_stdout, stderr, server|
      input.close
      address = Timeout.timeout(10) { stderr.gets }.to_s[%r{http://\S+}]
      expect(address).not_to be_nil
      yield URI(address), server
    ensure
      Process.kill('INT', server.pid) if server.alive?
    end
  end

  def submit_in_browser(input)
    with_review do |uri, server|
      headers = { 'Content-Type' => 'application/json', 'Origin' => "http://#{uri.host}:#{uri.port}" }
      response = Net::HTTP.post(uri, JSON.generate(input), headers)
      expect(response.code).to eq('200')
      expect(Timeout.timeout(10) { server.value }).to be_success
      JSON.parse(response.body).fetch('message')
    end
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

  it 'interprets a question from an older client as new revision feedback' do
    result = submission.submit(clarification)
    expect(result).to include('action' => 'feedback_submitted')
    expect(result.fetch('record')).to include('decision' => 'feedback',
                                              'overall_feedback' => clarification.fetch('question'))
    expect(submission.submit(clarification)).to eq(result)
    expect(store.numbered("#{base}/clarifications")).to be_empty
    expect(store.numbered("#{base}/focus-selections")).to be_empty
    expect(artifacts.status).to include('phase' => 'design', 'action' => 'revise',
                                        'feedback' => "#{base}/decision.json")
  end

  it 'records rejection without publishing or replacing Focus' do
    focus = exchange.import(approval.except('decision'))
    result = submission.submit(rejection)
    expect(result).to include('action' => 'rejected')
    expect(result.dig('record', 'reason')).to eq(rejection.fetch('reason'))
    expect(submission.submit(rejection)).to eq(result)
    expect(exchange.read(*draft_args)['selection']).to eq(focus)
  end

  it 'recovers a saved approval and later progress with no decision stdout' do
    expect(submit_in_browser(approval)).to include('Design approval saved.', 'Resume Comprehension Workflow')
    expect(resume_in_new_process).to include('phase' => 'requirement_extraction', 'action' => 'extract')
    path = "#{base}/decision.json"
    expect(store.record(path)).to include('decision' => 'approve', 'design' => @design)
    expect(store.numbered("#{base}/focus-selections").size).to eq(1)
    artifacts.write("#{base}/requirements/1.json", {
                      'design' => @design, 'approval' => path, 'recorded_at' => Time.now.utc.iso8601,
                      'requirements' => [{ 'id' => 'BR-001', 'description' => 'Normalize the input',
                                           'design_location' => 'Purpose' }]
                    })
    expect(resume_in_new_process).to include('phase' => 'test_preparation', 'action' => 'prepare')
  end

  it 'recovers a saved rejection and its reason with no decision stdout' do
    message = submit_in_browser(rejection)
    expect(message).to include('Design rejection saved.', 'must revise the design', 'Resume Comprehension Workflow')
    path = "#{base}/decision.json"
    expect(resume_in_new_process).to include('phase' => 'design', 'action' => 'revise', 'rejection' => path)
    expect(store.record(path)).to include('decision' => 'reject', 'reason' => rejection.fetch('reason'))
    expect(store.numbered("#{base}/focus-selections")).to be_empty
  end

  it 'recovers every annotation on the same target without the server result' do
    annotation = { 'target_id' => 'BLOCK-001', 'target_type' => 'logical_block',
                   'category' => 'correct', 'comment' => 'Keep the base letter when removing combining marks.' }
    annotations = [annotation, annotation.merge('comment' => 'Check decomposed input as well.'), annotation.dup]
    message = submit_in_browser(valid.merge('decision' => 'feedback', 'annotations' => annotations,
                                            'overall_feedback' => clarification.fetch('question')))
    expect(message).to include('Design feedback saved.', 'next minor revision', 'Resume Comprehension Workflow')
    path = "#{base}/decision.json"
    expect(resume_in_new_process).to include('phase' => 'design', 'action' => 'revise', 'feedback' => path)
    expect(store.record(path)).to include('annotations' => annotations, 'design' => @design)
    expect(store.numbered("#{base}/focus-selections")).to be_empty
  end

  it 'recovers historical unanswered questions and saves answers without changing their original identity' do
    paths = (1..2).map { |number| "#{base}/clarifications/#{number}.json" }
    paths.zip([clarification.fetch('question'), 'What happens to punctuation?']).each do |path, question|
      artifacts.write(path, { 'design' => @design, 'question' => question, 'recorded_at' => Time.now.utc.iso8601 })
    end
    expect(resume_in_new_process).to include('action' => 'decide', 'unanswered_clarifications' => paths)
    first, second = paths
    answered = store.record(first).merge('answer' => 'Yes, normalization keeps the base letter.')
    artifacts.write(first, answered)
    expect(store.record(first)).to eq(answered)
    expect do
      artifacts.write(first, answered.merge('answer' => 'different'))
    end.to raise_error(error, /would be overwritten/)
    expect(resume_in_new_process).to include('action' => 'decide', 'unanswered_clarifications' => [second])
    expect(store.exist?("#{base}/decision.json")).to be(false)
  end

  it 'reopens the pending review after an interruption and preserves its Basis and approval guard' do
    before = store.persisted_paths.to_h { |path| [path, store.read(path)] }
    with_review do |uri, server|
      expect(Net::HTTP.get_response(uri).code).to eq('200')
      expect(server).to be_alive
      Process.kill('INT', server.pid)
      expect(Timeout.timeout(10) { server.value }.exitstatus).to eq(1)
    end
    expect(resume_in_new_process).to include('phase' => 'design_review', 'action' => 'decide', 'design' => @design)
    expect do
      artifacts.write("#{base}/implementation/1.json", { 'design' => @design, 'status' => 'in_progress' })
    end.to raise_error(error, /implementation is not the next step/)

    with_review do |uri, _server|
      expect(Net::HTTP.get_response(uri).code).to eq('200')
    end
    expect(store.persisted_paths.to_h { |path| [path, store.read(path)] }).to eq(before)
  end

  it 'serves the Design Review with all assets from the packaged controller' do
    cli = File.expand_path('../skills/comprehension-workflow/runtime/bin/comprehension-artifacts', __dir__)
    with_review(executable: cli) do |uri, _server|
      response = Net::HTTP.get_response(uri)
      expect(response.code).to eq('200')
      expect(response.body).to include('<style>', 'id="review-submission"', '<script>')
    end
  end
end
