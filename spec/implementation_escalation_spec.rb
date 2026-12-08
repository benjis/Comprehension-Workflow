# frozen_string_literal: true

require 'fileutils'
require 'open3'
require 'rbconfig'
require 'tmpdir'
require_relative '../lib/comprehension_workflow/artifacts'
require_relative '../lib/comprehension_workflow/implementation_discoveries'

RSpec.describe 'Implementation escalations' do
  let(:artifacts) { ComprehensionWorkflow::Artifacts.new(@project, 'refund') }
  let(:error) { ComprehensionWorkflow::ArtifactError }
  let(:version) { 'v1.0' }
  let(:base) { "versions/#{version}" }
  let(:attempt) { "#{base}/implementation/1.json" }
  let(:time) { '2026-11-26T00:00:00Z' }
  let(:source_path) { File.join(@project, 'refund.rb') }
  let(:draft) do
    <<~MARKDOWN
      # Refund

      ## Design Rationale

      ## Structured Behavioral Pseudocode

      ```text
      Refunds
        issue(payment, amount, request_id) -> Result
          BLOCK-001 | Reject excessive and repeated refunds | Rationale —
          Reject the refund if the amount exceeds the remaining balance.
          Return the previous result when the same request is retried.
      ```
    MARKDOWN
  end
  let(:implementation) do
    <<~RUBY
      def refund(payment, amount, request_id)
        raise AmountTooHigh if amount > payment.refundable_balance
        payment.with_lock { refund_once(payment, amount, request_id) }
        raise TooOld if payment.created_at < 90.days.ago
        raise Forbidden unless operator.support_manager?
        payment.update!(state: :manual_review)
        enqueue_retry(payment, request_id)
      end
    RUBY
  end

  around do |example|
    Dir.mktmpdir('implementation-escalations') do |project|
      @project = project
      example.run
    end
  end

  before do
    File.write(source_path, implementation)
    prepare_attempt
  end

  def prepare_attempt
    artifacts.create('slice_id' => 'refund', 'title' => 'Refund', 'goal' => 'Refund once',
                     'scope' => 'Refund rules', 'created_at' => time)
    @design = artifacts.draft(version, draft)
    artifacts.review(version)
    artifacts.decision(version, @design.fetch('sha256'), 'approve', 'human_response' => 'Approved')
    common = { 'design' => @design, 'approval' => "#{base}/decision.json" }
    requirements = "#{base}/requirements/1.json"
    test_plan = "#{base}/test-plans/1.json"
    requirement = { 'id' => 'BR-001', 'description' => 'Refund at most once', 'design_location' => 'Refunds' }
    artifacts.write(requirements, common.merge('recorded_at' => time, 'requirements' => [requirement]))
    prepare_plan(common, requirements, test_plan)
    artifacts.write(attempt, common.merge('requirements' => requirements, 'test_plan' => test_plan,
                                          'started_at' => time, 'status' => 'in_progress'))
  end

  def prepare_plan(common, requirements, path)
    test_case = { 'id' => 'AT-001', 'requirement_ids' => ['BR-001'], 'intent' => 'Retry a refund',
                  'tests' => [], 'gap' => { 'reason' => 'Test fixture', 'planned_check' => 'Inspect example' } }
    plan = common.merge('requirements' => requirements, 'intents_recorded_at' => time,
                        'prepared_at' => nil, 'cases' => [test_case])
    artifacts.write(path, plan)
    artifacts.write(path, plan.merge('prepared_at' => time))
  end

  def candidate(number, relation, line, fact, comparison)
    { 'id' => format('IMPL-%03d', number), 'relation' => relation, 'fact' => fact, 'comparison' => comparison,
      'source' => { 'path' => 'refund.rb', 'sha256' => Digest::SHA256.file(source_path).hexdigest, 'line' => line },
      'design_line' => 11, 'block_ids' => ['BLOCK-001'] }
  end

  def lock
    candidate(1, 'new_compatible', 3, 'The refund runs under a payment row lock.',
              'The lock ensures approved idempotency for simultaneous retries.')
  end

  def already_designed
    candidate(2, 'already_designed', 2, 'Rejects an amount above the remaining balance.',
              'The approved design already requires this check.')
  end

  def unclear
    candidate(3, 'needs_context', 7, 'Failed retries enqueue another attempt.',
              'The design does not make clear whether an exhausted retry changes the response.')
  end

  def payload(candidates = [lock])
    { 'design' => @design.dup, 'implementation' => attempt, 'candidates' => candidates }
  end

  def run_query(candidates = [lock])
    artifacts.implementation_escalations(payload(candidates))
  end

  def cli(*args, bytes: '', command: 'implementation-escalations')
    executable = File.expand_path('../bin/comprehension-artifacts', __dir__)
    Open3.capture3(RbConfig.ruby, executable, '--project', @project, '--slice', 'refund',
                   command, *args, stdin_data: bytes, chdir: @project)
  end

  it 'uses only the current in-progress attempt and exact approved design' do
    expect(run_query).to include('design' => @design, 'implementation' => attempt)
    %w[slice_id version path sha256].zip(['other', 'v2.0', 'other.md', '0' * 64]).each do |key, value|
      input = payload
      input['design'][key] = value
      expect { artifacts.implementation_escalations(input) }.to raise_error(error, /design/i)
    end
    wrong_attempt = payload.merge('implementation' => "#{base}/implementation/2.json")
    expect { artifacts.implementation_escalations(wrong_attempt) }.to raise_error(error, /attempt|implementation/i)
    File.write(artifacts.store.path("#{base}/draft.md"), "#{draft}\nChanged.")
    expect { run_query }.to raise_error(error, /design|draft/i)
  end

  it 'checks source file type, containment, encoding, digest and line' do
    invalid_utf8 = File.join(@project, 'invalid.rb')
    File.binwrite(invalid_utf8, "\xff\n".b)
    Dir.mkdir(File.join(@project, 'versions'))
    File.symlink(source_path, File.join(@project, 'symlink.rb'))
    [
      [{ 'path' => '../refund.rb' }, /path/],
      [{ 'path' => source_path }, /path/],
      [{ 'path' => 'missing.rb' }, /missing\.rb/],
      [{ 'path' => 'symlink.rb' }, /symlink/],
      [{ 'path' => 'versions' }, /versions/],
      [{ 'path' => 'invalid.rb', 'sha256' => Digest::SHA256.file(invalid_utf8).hexdigest }, /UTF-8/],
      [{ 'sha256' => '0' * 64 }, /sha256|digest/i],
      [{ 'line' => 0 }, /line/],
      [{ 'line' => 99 }, /line/],
      [{ 'line' => 2.0 }, /line/]
    ].each do |changes, diagnostic|
      input = lock
      input['source'].merge!(changes)
      expect { run_query([input]) }.to raise_error(error, diagnostic)
    end
    stale = lock
    File.write(source_path, "#{implementation}# Changed\n")
    expect { run_query([stale]) }.to raise_error(error, /sha256|digest/i)
  end

  it 'checks design lines and optional block links' do
    expect(run_query.fetch('candidates').first.fetch('block_ids')).to eq(['BLOCK-001'])
    [0, 99, '11'].each do |line|
      expect { run_query([lock.merge('design_line' => line)]) }.to raise_error(error, /design_line/)
    end
    [%w[BLOCK-009], %w[BLOCK-001 BLOCK-001], [''], 'BLOCK-001'].each do |ids|
      expect { run_query([lock.merge('block_ids' => ids)]) }.to raise_error(error, /block_ids/)
    end
    expect(run_query([lock.except('block_ids')]).fetch('action')).to eq('continue')
    expect(run_query([lock.merge('block_ids' => [])]).fetch('action')).to eq('continue')
  end

  it 'distinguishes behavior already designed from a compatible discovery' do
    known, discovered = run_query([already_designed, lock]).fetch('candidates')
    expect(known).to eq(already_designed.merge('status' => 'unchanged'))
    expect(discovered).to eq(lock.merge('status' => 'compatible'))
  end

  it 'records one compatible discovery and reuses an exact retry' do
    input = payload
    stdout, stderr, status = cli(bytes: JSON.generate(input), command: 'record-implementation-discovery')
    expect(status).to be_success, stderr
    entry = JSON.parse(stdout).fetch('discovery')
    path = entry.fetch('path')
    expect(path).to eq("#{attempt.delete_suffix('.json')}/implementation-discoveries/1.json")
    expect(artifacts.store.record(path)).to include('design' => @design, 'implementation' => attempt,
                                                    'related' => ['BLOCK-001'],
                                                    'finding' => lock.merge('status' => 'compatible'))
    journal = ComprehensionWorkflow::ImplementationDiscoveries.new(artifacts)
    expect(journal.register(input).fetch('discovery')).to eq(entry)
    duplicate = payload([lock.merge('fact' => 'Different fact')])
    expect { journal.register(duplicate) }.to raise_error(error, /different registration/)
    expect(journal.register(payload([unclear]))).to include('action' => 'needs_context')
    expect(artifacts.store.numbered(File.dirname(path))).to eq([path])
    File.unlink(artifacts.store.path(path))
    expect { artifacts.resume }.to raise_error(error, /implementation-discoveries.*missing/)
  end

  it 'routes unapproved behavior and unclear authority without hiding other findings' do
    expect(run_query([lock, unclear])).to include('action' => 'needs_context')
    conflicts = [
      candidate(4, 'design_conflict', 4, 'Refunds after 90 days are rejected.',
                'An eligible refund on day 91 now fails; no refund deadline was approved.'),
      candidate(5, 'design_conflict', 5, 'Only support managers can refund.',
                'The new authorization condition was not approved.'),
      candidate(6, 'design_conflict', 6, 'Refunds move payments to manual review.',
                'The new payment state transition was not approved.')
    ]
    input = [lock, unclear, *conflicts, already_designed]
    result = run_query(input)
    expect(result.fetch('action')).to eq('design_defect_required')
    expect(result.fetch('candidates').map { |entry| entry.fetch('status') }).to eq(
      %w[compatible needs_context design_defect_required design_defect_required design_defect_required unchanged]
    )
    expect(result.fetch('candidates').map { |entry| entry.fetch('id') }).to eq(input.map { |entry| entry.fetch('id') })
  end

  it 'rejects invalid candidates and emits no partial JSON' do
    good = JSON.generate(payload)
    filename = File.join(@project, 'input.json')
    File.write(filename, good)
    [[], ['-'], [filename]].each do |args|
      stdout, stderr, status = cli(*args, bytes: good)
      expect(status).to be_success, stderr
      expect(JSON.parse(stdout)).to eq(run_query)
    end
    invalid = [
      [good.sub('"fact":', '"fact":"duplicate","fact":'), /duplicate/i],
      [JSON.generate(payload([lock, lock])), /IMPL-001/],
      [JSON.generate(payload([lock, unclear.merge('id' => 'IMPL-000')])), /id/],
      [JSON.generate(payload([lock, unclear.merge('fact' => ' ')])), /fact/],
      [JSON.generate(payload([lock, unclear.merge('relation' => 'undecided')])), /relation/],
      [JSON.generate(payload([lock, unclear.merge('assessments' => [])])), /assessments/],
      [JSON.generate(payload([lock.merge('assessments' => [])])), /assessments/],
      [JSON.generate(payload([lock.merge('extra' => true)])), /extra/]
    ]
    invalid.each do |bytes, diagnostic|
      stdout, stderr, status = cli(bytes: bytes)
      expect(status).not_to be_success
      expect(stdout).to be_empty
      expect(stderr).to match(diagnostic)
    end
  end

  it 'returns deterministic results without writing workflow state' do
    state = artifacts.status
    before = artifacts.store.persisted_paths.to_h { |path| [path, artifacts.store.read(path)] }
    expect(run_query).to eq(run_query)
    expect(run_query([])).to include('action' => 'continue', 'candidates' => [])
    expect(artifacts.status).to eq(state)
    after = artifacts.store.persisted_paths.to_h { |path| [path, artifacts.store.read(path)] }
    expect(after).to eq(before)
  end
end
