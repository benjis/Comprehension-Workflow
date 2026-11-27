# frozen_string_literal: true

require 'fileutils'
require 'open3'
require 'rbconfig'
require 'tmpdir'
require_relative '../lib/comprehension_workflow/artifacts'

RSpec.describe 'Policy snapshots' do
  let(:artifacts) { ComprehensionWorkflow::Artifacts.new(@project, 'refund') }
  let(:store) { artifacts.store }
  let(:snapshot_path) { 'versions/v1.0/policy-snapshot.json' }
  let(:review_path) { 'versions/v1.0/review.json' }
  let(:config) { File.join(@project, '.comprehension-workflow/comprehension-policy.yml') }
  let(:error) { ComprehensionWorkflow::ArtifactError }
  let(:time) { '2026-11-26T00:00:00Z' }
  let(:draft) { File.binread(File.join(__dir__, 'fixtures/design_index/refund-design-draft.md')) }
  let(:sha) { @design.fetch('sha256') }

  around do |example|
    Dir.mktmpdir('policy-snapshot-spec') do |project|
      @project = project
      example.run
    end
  end

  before do
    artifacts.create('slice_id' => 'refund', 'title' => 'Refund', 'goal' => 'Refund once',
                     'scope' => 'Refund logic', 'created_at' => time)
    @design = artifacts.draft('v1.0', draft)
  end

  def change_policy(level)
    File.write(config, "version: 1\ncategories:\n  concurrency_reliability: {level: #{level}}\n")
  end

  def current_policy
    artifacts.policy_for_design('v1.0', sha)
  end

  def decide(review, choice = 'approve', digest: review.dig('policy_snapshot', 'sha256'))
    design = review.fetch('design')
    response = { 'human_response' => choice }
    response['reason'] = 'Revise the design' if choice == 'reject'
    response['policy_sha256'] = digest unless digest.nil?
    artifacts.decision(design.fetch('version'), design.fetch('sha256'), choice, response)
  end

  def start_attempt(review)
    decision = decide(review)
    common = { 'design' => decision.fetch('design'), 'approval' => 'versions/v1.0/decision.json' }
    req = 'versions/v1.0/requirements/1.json'
    plan = 'versions/v1.0/test-plans/1.json'
    requirement = { 'id' => 'BR-001', 'description' => 'Refund at most once', 'design_location' => 'Purpose' }
    artifacts.write(req, common.merge('recorded_at' => time, 'requirements' => [requirement]))
    test_case = { 'id' => 'AT-001', 'requirement_ids' => ['BR-001'], 'intent' => 'Retry a refund', 'tests' => [],
                  'gap' => { 'reason' => 'Fixture', 'planned_check' => 'Inspect example' } }
    test_plan = common.merge('requirements' => req, 'intents_recorded_at' => time, 'cases' => [test_case])
    artifacts.write(plan, test_plan.merge('prepared_at' => nil))
    artifacts.write(plan, test_plan.merge('prepared_at' => time))
    path = 'versions/v1.0/implementation/1.json'
    artifacts.write(path, common.merge('requirements' => req, 'test_plan' => plan, 'started_at' => time,
                                       'status' => 'in_progress'))
    path
  end

  def b3_level
    index = artifacts.design_index('v1.0', sha)
    blocks = index.fetch('blocks').to_h do |block|
      assessment = { 'category' => 'concurrency_reliability', 'line' => block.dig('range', 'start_line'),
                     'reason' => 'Test historical concurrency rules.' }
      [block.fetch('id'), { 'assessments' => [assessment] }]
    end
    artifacts.design_recommendations('design' => @design, 'blocks' => blocks).dig('blocks', 0, 'level')
  end

  def b4_level(attempt)
    contents = "payment.with_lock { refund_once }\n"
    File.write(File.join(@project, 'refund.rb'), contents)
    source = { 'path' => 'refund.rb', 'sha256' => Digest::SHA256.hexdigest(contents), 'line' => 1 }
    candidate = { 'id' => 'IMPL-001', 'relation' => 'new_compatible', 'fact' => 'A row lock serializes refunds.',
                  'comparison' => 'Preserves approved idempotency.', 'source' => source, 'design_line' => 1,
                  'assessments' => [{ 'category' => 'concurrency_reliability', 'reason' => 'Serializes retries.' }] }
    artifacts.implementation_escalations('design' => @design, 'implementation' => attempt,
                                         'candidates' => [candidate]).dig('candidates', 0, 'level')
  end

  def persist(path, value)
    File.write(store.path(path), JSON.pretty_generate(value))
  end

  it 'publishes one complete snapshot on first review under the slice lock' do
    File.write(config, "version: 0\n")
    expect { artifacts.review('v1.0') }.to raise_error(error, /comprehension-policy.*version/)
    expect(store).not_to be_exist(snapshot_path)
    expect(store).not_to be_exist(review_path)

    change_policy('summary')
    reviews = Array.new(2) do
      Thread.new { ComprehensionWorkflow::Artifacts.new(@project, 'refund').review('v1.0') }
    end.map(&:value)
    expect(reviews.uniq.length).to eq(1)
    saved = store.record(snapshot_path)
    expect(saved).to include('schema_version' => 1, 'design' => @design,
                             'policy' => ComprehensionWorkflow::Policy.load_for_project(@project))
    expect(reviews.first.fetch('policy_snapshot')).to eq('path' => snapshot_path, 'sha256' => saved['policy_sha256'])
  end

  it 'uses frozen rules for B3 and B4 and freezes fresh rules for the next version' do
    old = artifacts.review('v1.0')
    expect(b3_level).to eq('walkthrough')
    change_policy('summary')
    expect(b3_level).to eq('walkthrough')
    attempt = start_attempt(old)
    expect(b4_level(attempt)).to eq('walkthrough')

    File.write(config, "version: [\n")
    expect(artifacts.review('v1.0')).to eq(old)
    expect(b3_level).to eq('walkthrough')
    expect(b4_level(attempt)).to eq('walkthrough')
    change_policy('summary')
    artifacts.write('versions/v1.0/design-defect.json',
                    'design' => @design, 'approval' => 'versions/v1.0/decision.json', 'phase' => 'implementation',
                    'design_location' => 'Purpose', 'reason' => 'Revise behavior', 'impact' => 'Refund policy',
                    'recorded_at' => time, 'evidence' => [])
    newer = artifacts.draft('v2.0', "#{draft}\nMore details.\n")
    artifacts.review('v2.0')
    new_policy = artifacts.policy_for_design('v2.0', newer.fetch('sha256'))
    expect(new_policy.dig('policy', 'categories', 'concurrency_reliability', 'level')).to eq('summary')
    expect(current_policy.dig('policy', 'categories', 'concurrency_reliability', 'level')).to eq('walkthrough')
  end

  it 'recovers an interrupted publication using the original snapshot' do
    allow(store).to receive(:save).and_call_original
    allow(store).to receive(:save).with(review_path, anything, replace: false)
                                  .and_raise(error, 'interrupted after snapshot')
    expect { artifacts.review('v1.0') }.to raise_error(error, /interrupted/)
    saved = store.read(snapshot_path)
    expect(store).not_to be_exist(review_path)

    File.write(config, "version: [\n")
    resumed = ComprehensionWorkflow::Artifacts.new(@project, 'refund')
    expect(resumed.resume).to include('action' => 'present')
    review = resumed.review('v1.0')
    expect(review.dig('policy_snapshot', 'sha256')).to eq(JSON.parse(saved).fetch('policy_sha256'))
    expect(store.read(snapshot_path)).to eq(saved)
  end

  it 'fails closed on lost, altered, malformed or mismatched snapshot history' do
    review = artifacts.review('v1.0')
    decide(review)
    raw = store.read(snapshot_path)
    File.unlink(store.path(snapshot_path))
    expect { artifacts.status }.to raise_error(error, /integrity.*policy-snapshot/i)
    expect { artifacts.review('v1.0') }.to raise_error(error, /policy-snapshot/)
    expect(store).not_to be_exist(snapshot_path)

    File.write(store.path(snapshot_path), '{broken')
    expect { current_policy }.to raise_error(error, /integrity.*policy-snapshot/i)
    parsed = JSON.parse(raw)
    persist(snapshot_path, parsed.merge('schema_version' => 4))
    expect { artifacts.resume }.to raise_error(error, /integrity.*schema_version/i)
    persist(snapshot_path, parsed.merge('design' => @design.merge('sha256' => '0' * 64)))
    expect { artifacts.status }.to raise_error(error, /integrity.*design/i)
    persist(snapshot_path, parsed.merge('policy_sha256' => '0' * 64))
    expect { current_policy }.to raise_error(error, /integrity.*sha256/i)

    File.write(store.path(snapshot_path), raw)
    persist(review_path, review.except('policy_snapshot'))
    expect { current_policy }.to raise_error(error, /integrity.*policy_snapshot/i)
    persist(review_path, review)
    decision_path = 'versions/v1.0/decision.json'
    persist(decision_path, store.record(decision_path).merge('policy_sha256' => '0' * 64))
    expect { artifacts.resume }.to raise_error(error, /integrity.*policy_sha256/i)
  end

  it 'binds approval and rejection to the presented policy digest' do
    first = artifacts.review('v1.0')
    expect { decide(first, digest: nil) }.to raise_error(error, /policy_sha256|policy.*sha-256/i)
    expect { decide(first, 'reject', digest: '0' * 64) }.to raise_error(error, /policy_sha256|policy.*sha-256/i)
    expect(artifacts.status).to include('action' => 'decide')
    rejected = decide(first, 'reject')
    expect(rejected.fetch('policy_sha256')).to eq(first.dig('policy_snapshot', 'sha256'))
    expect(decide(first, 'reject')).to eq(rejected)
    change_policy('summary')
    artifacts.draft('v2.0', "#{draft}\nRevision.\n")
    second = artifacts.review('v2.0')
    expect { decide(second, digest: rejected.fetch('policy_sha256')) }.to raise_error(error, /policy/i)
    expect(decide(second).fetch('policy_sha256')).to eq(second.dig('policy_snapshot', 'sha256'))
  end

  it 'keeps legacy reviews and completed history readable without backfilling a snapshot' do
    legacy = { 'design' => @design, 'prepared_at' => time }
    persist(review_path, legacy)
    expect(artifacts.review('v1.0')).to eq(legacy)
    attempt = start_attempt(legacy)
    change_policy('summary')
    expect(current_policy).to include('policy_source' => 'legacy_live', 'policy_sha256' => nil)
    expect(b3_level).to eq('summary')
    expect(b4_level(attempt)).to eq('summary')
    expect(store.record(review_path)).to eq(legacy)
    expect(store.record('versions/v1.0/decision.json')).not_to have_key('policy_sha256')
    expect(store).not_to be_exist(snapshot_path)
    expect(artifacts.resume).to include('action' => 'resume_attempt')
  end

  it 'hashes canonical UTF-8 policy data and preserves array order' do
    File.write(config, <<~YAML)
      # Some comments
      version: 1
      categories:
        custom: {level: summary, description: 保留规则}
    YAML
    first = decide(artifacts.review('v1.0'), 'reject').fetch('policy_sha256')
    File.write(config, <<~YAML)
      categories:
        custom: {description: 保留规则, level: summary}
      version: 1 # Other layout
    YAML
    artifacts.draft('v2.0', draft)
    second = artifacts.review('v2.0').dig('policy_snapshot', 'sha256')
    expect(second).to eq(first)

    policy = current_policy.fetch('policy')
    actions = policy.dig('profiles', 'walkthrough', 'implementation')
    expect(actions.length).to be > 1
    baseline = ComprehensionWorkflow::PolicySnapshot.digest(policy)
    actions.reverse!
    expect(ComprehensionWorkflow::PolicySnapshot.digest(policy)).not_to eq(baseline)
  end

  def cli(version, digest)
    executable = File.expand_path('../bin/comprehension-artifacts', __dir__)
    Open3.capture3(RbConfig.ruby, executable, '--project', @project, '--slice', 'refund',
                   'policy-for-design', version, digest)
  end

  it 'reads exact reviewed history by CLI and refuses unreviewed or stale identities' do
    stdout, stderr, status = cli('v1.0', sha)
    expect(status).not_to be_success
    expect(stdout).to be_empty
    expect(stderr).to match(/review/i)
    review = artifacts.review('v1.0')
    stdout, stderr, status = cli('v1.0', sha)
    expect(status).to be_success, stderr
    expect(JSON.parse(stdout)).to include('design' => @design, 'policy_source' => 'snapshot',
                                          'policy_sha256' => review.dig('policy_snapshot', 'sha256'))
    stdout, stderr, status = cli('v1.0', '0' * 64)
    expect(status).not_to be_success
    expect(stdout).to be_empty
    expect(stderr).to match(/sha-256/i)
  end
end
