# frozen_string_literal: true

require 'tmpdir'
require 'net/http'
require 'open3'
require 'timeout'
require_relative '../lib/comprehension_workflow/review_submission'

RSpec.describe ComprehensionWorkflow::ReviewSubmission do
  let(:artifacts) { ComprehensionWorkflow::Artifacts.new(@project, 'refund-review') }
  let(:submission) { described_class.new(artifacts) }
  let(:error) { ComprehensionWorkflow::ArtifactError }
  let(:store) { artifacts.store }
  let(:base) { 'versions/v1.0' }
  let(:draft_args) { @design.values_at('version', 'sha256') }
  let(:valid) { { 'schema_version' => 1, 'design' => @design } }
  let(:approval) { valid.merge('decision' => 'approve') }
  let(:rejection) { valid.merge('decision' => 'reject', 'reason' => 'Preserve the first result.') }

  around do |example|
    Dir.mktmpdir do |project|
      @project = project
      example.run
    end
  end

  before do
    fixture = File.join(__dir__, 'fixtures/design_index/refund-design-draft.md')
    artifacts.create('slice_id' => 'refund-review', 'title' => 'Refund',
                     'goal' => 'Read refunds', 'scope' => 'Review fixture', 'created_at' => Time.now.utc.iso8601)
    @design = artifacts.draft('v1.0', File.read(fixture))
    artifacts.review('v1.0')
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

  it 'binds approval to the exact design and reuses an identical decision' do
    wrong_design = approval.merge('design' => @design.merge('sha256' => '0' * 64))
    expect { submission.submit(wrong_design) }.to raise_error(error, /Design Identity/)
    expect { submission.submit(approval.merge('overrides' => [])) }.to raise_error(error, /fields/)
    expect { submission.submit(rejection.merge('reason' => '')) }.to raise_error(error, /reason/)
    expect(store.exist?("#{base}/decision.json")).to be(false)

    result = submission.submit(approval)
    expect(result).to include('action' => 'approved')
    expect(result.fetch('record').keys).to contain_exactly('design', 'review', 'decision', 'recorded_at',
                                                           'human_response')
    expect(submission.submit(approval.to_a.reverse.to_h)).to eq(result)
    expect { submission.submit(rejection) }.to raise_error(error, /cannot be changed/)
  end

  it 'checks the request origin and the exact presentation before accepting a decision' do
    with_review do |uri, server|
      headers = { 'Content-Type' => 'application/json', 'Origin' => "http://#{uri.host}:#{uri.port}" }
      wrong_design = approval.merge('design' => @design.merge('sha256' => '0' * 64))
      expect(Net::HTTP.post(uri, JSON.generate(wrong_design), headers).code).to eq('400')
      expect(Net::HTTP.post(uri, JSON.generate(approval), headers.merge('Origin' => 'https://example.test')).code)
        .to eq('403')
      expect(store.exist?("#{base}/decision.json")).to be(false)
      expect(server).to be_alive
      expect(Net::HTTP.post(uri, JSON.generate(approval), headers).code).to eq('200')
      expect(Timeout.timeout(10) { server.value }).to be_success
    end
  end

  it 'recovers a saved approval and later progress with no decision stdout' do
    expect(submit_in_browser(approval)).to include('Design approval saved.', 'Resume Comprehension Workflow')
    expect(resume_in_new_process).to include('phase' => 'requirement_extraction', 'action' => 'extract')
    path = "#{base}/decision.json"
    expect(store.record(path)).to include('decision' => 'approve', 'design' => @design)
    artifacts.write("#{base}/requirements/1.json", {
                      'design' => @design, 'approval' => path, 'recorded_at' => Time.now.utc.iso8601,
                      'requirements' => [{ 'id' => 'BR-001', 'description' => 'Always return the same refund on retry',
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
  end

  it 'recovers every annotation on the same target without the server result' do
    annotation = { 'target_id' => 'BLOCK-001', 'target_type' => 'logical_block',
                   'category' => 'correct', 'comment' => 'Use the same identifier through the retry.' }
    annotations = [annotation, annotation.merge('comment' => 'Include the failure case.'), annotation.dup]
    message = submit_in_browser(valid.merge('decision' => 'feedback', 'annotations' => annotations,
                                            'overall_feedback' => 'How is the existing refund found?'))
    expect(message).to include('Design feedback saved.', 'next minor revision', 'Resume Comprehension Workflow')
    path = "#{base}/decision.json"
    expect(resume_in_new_process).to include('phase' => 'design', 'action' => 'revise', 'feedback' => path)
    expect(store.record(path)).to include('annotations' => annotations, 'design' => @design)
  end

  it 'reopens the pending review after an interruption and preserves the approval guard' do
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
