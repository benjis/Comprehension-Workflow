# frozen_string_literal: true

require 'tmpdir'
require_relative '../skills/cw/runtime/lib/comprehension_workflow/artifacts'
require_relative '../skills/cw/runtime/lib/comprehension_workflow/implementation/commit_gate'
require_relative '../skills/cw/runtime/lib/comprehension_workflow/interaction'

RSpec.describe ComprehensionWorkflow::Artifacts do
  let(:artifacts) { described_class.new(@project, 'example') }
  let(:store) { artifacts.store }
  let(:error) { ComprehensionWorkflow::ArtifactError }
  let(:time) { '2026-11-24T10:00:00Z' }
  let(:base) { 'versions/v1' }
  let(:draft) { "# Example\n\n## Goal & Scope\n\nShow the selected ID.\n" }

  around do |example|
    Dir.mktmpdir('comprehension-spec') do |project|
      @project = project
      example.run
    end
  end

  def initialize_slice
    artifacts.create({
                       'slice_id' => 'example', 'title' => 'Example', 'goal' => 'Show an ID',
                       'scope' => 'Selection output', 'created_at' => time
                     })
  end

  def present
    initialize_slice
    artifacts.draft(draft)
  end

  def approve
    present
    artifacts.approve('human_response' => 'Approved')
  end

  def approval_fields
    { 'design' => store.design('v1'), 'approval' => "#{base}/decision.json" }
  end

  def save_requirements
    approve
    persist_requirements
  end

  def persist_requirements
    requirement = { 'id' => 'BR-001', 'description' => 'Show the selected ID', 'design_location' => 'Purpose' }
    record = approval_fields.merge('recorded_at' => time, 'requirements' => [requirement])
    artifacts.write("#{base}/requirements/1.json", record)
  end

  def plan
    approval_fields.merge(
      'requirements' => "#{base}/requirements/1.json", 'intents_recorded_at' => time, 'prepared_at' => time,
      'cases' => [{ 'id' => 'AT-001', 'requirement_ids' => ['BR-001'], 'intent' => 'Show the selected ID',
                    'tests' => [{ 'path' => 'spec/example_spec.rb', 'case' => 'shows the ID' }], 'gap' => nil }]
    )
  end

  def init_git_repo
    return if File.directory?(File.join(@project, '.git'))

    git('init', '-qb', 'feat/implementation/example')
    git('config', 'user.name', 'Artifact Test')
    git('config', 'user.email', 'test@example.test')
    git('config', 'commit.gpgsign', 'false')
    git('config', 'core.hooksPath', File::NULL)
    File.write(File.join(@project, 'README.md'), "# Example\n")
    git('add', 'README.md')
    git('commit', '-qm', 'Baseline')
  end

  def prepare_plan
    init_git_repo
    save_requirements
    FileUtils.mkdir_p(File.join(@project, 'spec'))
    File.write(File.join(@project, 'spec', 'example_spec.rb'), <<~RUBY)
      RSpec.describe "selection" do
        it("shows the ID") { expect("42").to eq("42") }
      end
    RUBY
    artifacts.write("#{base}/test-plans/1.json", plan)
  end

  def attempt
    approval_fields.merge('requirements' => "#{base}/requirements/1.json", 'test_plan' => "#{base}/test-plans/1.json",
                          'status' => 'ready_for_verification', 'recorded_at' => time,
                          'summary' => 'Prepared selection output', 'changes' => ['spec/example_spec.rb'])
  end

  def candidate_source(_number)
    init_git_repo
    git('add', 'spec/example_spec.rb')
    git('commit', '-qm', 'Candidate') unless git('status', '--porcelain', '--', 'spec/example_spec.rb').empty?
    { 'kind' => 'git_commit', 'commit' => git('rev-parse', 'HEAD'), 'scope' => ['spec/'] }
  end

  def ready_candidate(number = 1, input = attempt, source: candidate_source(number), test_runs: [])
    path = "#{base}/implementation/#{number}.json"
    record = input.merge('status' => 'ready_for_verification', 'recorded_at' => time,
                         'summary' => 'Prepared selection output', 'changes' => ['spec/example_spec.rb'],
                         'test_runs' => test_runs, 'source' => source)
    artifacts.write(path, record)
  end

  def report(candidate, run, number = 1)
    candidate.slice('design', 'approval', 'requirements', 'test_plan', 'source').merge(
      'implementation' => "#{base}/implementation/#{number}.json", 'verifier' => 'test-context-example',
      'recorded_at' => time, 'environment' => RUBY_DESCRIPTION,
      'design_review' => 'Checked Purpose and responsibilities',
      'test_runs' => [run], 'checks' => [], 'findings' => [], 'follow_up' => [], 'result' => 'conformant',
      'requirements_results' => [{ 'requirement_id' => 'BR-001', 'status' => 'verified',
                                   'evidence_ids' => [run['id']], 'summary' => 'RSpec checked the ID' }]
    )
  end

  def capture(number = 1, argv = [RbConfig.ruby, '-S', 'rspec', 'spec/example_spec.rb'])
    output = "#{base}/verification/#{number}/run.log"
    ComprehensionWorkflow::Implementation::CommandCapture.new(store).run(output, 'RUN-001', '.', argv)
  end

  def completion(verification, number = 1)
    verification.slice('design', 'approval', 'requirements', 'test_plan', 'implementation').merge(
      'status' => 'complete', 'completed_at' => time, 'verification' => "#{base}/verification/#{number}.json"
    )
  end

  def interaction(*args)
    ComprehensionWorkflow::Interaction.new(@project, 'example').run(args)
  end

  it 'leaves review, approval and completion artifacts readable and unchanged' do
    expect(artifacts.status).to include('action' => 'initialize')
    prepare_plan
    candidate = ready_candidate
    run = capture
    expect(run).to include('exit_code' => 0, 'passed' => 1, 'failed' => 0, 'skipped' => 0)
    expect(store.read(run['output'])).to include('1 example, 0 failures')
    verification = report(candidate, run)
    artifacts.write("#{base}/verification/1.json", verification)

    cli = File.expand_path('../bin/comprehension-artifacts', __dir__)
    stdout, status = Open3.capture2e(RbConfig.ruby, cli, '--project', @project, '--slice', 'example',
                                     'check', 'verification', 'record_completion')
    expect(status).to be_success
    expect(JSON.parse(stdout)).to include('verification' => "#{base}/verification/1.json")
    expect(interaction.fetch('actions')).to include('Finish', 'Walkthrough / Explain')
    File.write(File.join(store.root, 'build-design.md'),
               "# Build Design\n\n- Source Commit: `#{candidate.dig('source', 'commit')}`\n")
    artifacts.write('completion.json', completion(verification))
    reader = described_class.new(@project, 'example')
    records = ["#{base}/v1.md", "#{base}/decision.json", 'completion.json']
    before = records.map { |path| store.read(path) }
    expect(records.map { |path| store.read(path) }).to eq(before)
    expect(reader.resume).to include('phase' => 'complete')
  end

  it 'detects tampering of a draft under review without a separate review.json' do
    presented = present
    expect(presented.fetch('sha256')).to eq(Digest::SHA256.hexdigest(draft))
    expect(artifacts.status).to include('action' => 'decide', 'version' => 'v1')
    File.write(store.path("#{base}/v1.md"), "#{draft}\n")
    expect(artifacts.approve.dig('design', 'sha256')).to eq(Digest::SHA256.hexdigest("#{draft}\n"))
    expect(store).to be_exist("#{base}/decision.json")
  end

  it 'persists feedback and requires a revised draft before the next decision' do
    present
    expect(artifacts.status).to include('action' => 'decide', 'version' => 'v1')
    expect { artifacts.feedback('feedback' => '  ') }.to raise_error(error, /nonempty text/)
    artifacts.feedback('feedback' => 'Specify the formatted output.')
    expect(artifacts.status).to include('action' => 'revise', 'version' => 'v1')
    artifacts.draft("#{draft}\nShow the ID on one line.\n")
    expect(artifacts.status).to include('action' => 'decide', 'version' => 'v2')
    approval = artifacts.approve
    expect(approval['supersedes']).to eq("#{base}/decision.json")
  end

  it 'requires approval and one-shot prepared test plans' do
    present
    expect { artifacts.write("#{base}/requirements/1.json", {}) }.to raise_error(error, /preparation/)
    artifacts.approve('human_response' => 'Approve')
    persist_requirements
    FileUtils.mkdir_p(File.join(@project, 'spec'))
    File.write(File.join(@project, 'spec', 'example_spec.rb'),
               "RSpec.describe('x') { it('y') { expect(1).to eq(1) } }\n")
    input = plan
    expect { artifacts.write("#{base}/test-plans/1.json", input.merge('prepared_at' => nil)) }
      .to raise_error(error, /prepared_at/)
    artifacts.write("#{base}/test-plans/1.json", input)
    input['cases'][0]['intent'] = 'A different intent'
    expect { artifacts.write("#{base}/test-plans/1.json", input) }.to raise_error(error, /overwritten/)
    expect(artifacts.status).to include('phase' => 'implementation', 'action' => 'implement')
  end

  it 'cannot complete when an evidence file has changed or a matching candidate has drifted' do
    prepare_plan
    candidate = ready_candidate
    run = capture
    verification = report(candidate, run)
    artifacts.write("#{base}/verification/1.json", verification)
    File.write(File.join(@project, 'spec/example_spec.rb'), '# changed')
    expect(artifacts.status).to include('action' => 'refresh_candidate')
    display = interaction
    expect(display).to include('current' => 'Implementation', 'mode' => 'Autonomous', 'source' => candidate['source'])
    expect(display.fetch('verification')).to match(/historical/)
    expect(display.fetch('actions')).not_to include('Finish')
    expect(interaction('implement')).to include('route' => 'refine')
    expect { artifacts.write('completion.json', completion(verification)) }.to raise_error(error, /conformant/)
    File.write(store.path(run['output']), 'altered')
    expect { artifacts.status }.to raise_error(error, /command output SHA-256/)
  end

  it 'refines a verified candidate and finishes only after fresh conformant verification' do
    prepare_plan
    display = interaction
    expect(display).to include('current' => 'Implementation', 'mode' => 'Autonomous')
    expect(display.fetch('actions')).to include('cw implement', 'Inspect current artifacts')
    expect(interaction('design')).to include('route' => 'unavailable')
    original = report(ready_candidate, capture)
    expect(interaction).to include('current' => 'Independent Verification', 'mode' => 'Autonomous')
    baseline = "#{base}/verification/1.json"
    artifacts.write(baseline, original)
    expect(artifacts.resume).to include('action' => 'record_completion', 'verification' => baseline)
    display = interaction
    expect(display).to include('current' => 'Verified Review', 'mode' => 'Human Decision')
    expect(display.fetch('actions')).to include('Walkthrough / Explain', 'Refine', 'Finish', 'cw learn')
    expect(display.fetch('phases').map { |phase| phase.fetch('id') }).not_to include('walkthrough')
    2.times do
      expect(interaction('walkthrough', 'spec/example_spec.rb')).to include('route' => 'walkthrough')
    end
    expect(interaction).to eq(display)
    expect(interaction('implement')).to include('route' => 'refine')
    expect(store).not_to be_exist('completion.json')
    expect { artifacts.write("#{base}/implementation/2.json", attempt) }.to raise_error(error, /refines/)

    refinement = attempt.merge('refines' => baseline)
    File.open(File.join(@project, 'spec/example_spec.rb'), 'a') { |file| file.puts('# Clarify selection test') }
    changed = ready_candidate(2, refinement)
    expect(artifacts.status).to include('action' => 'verify', 'version' => 'v1')
    expect(changed['source']).not_to eq(original['source'])
    finding = { 'id' => 'F-001', 'category' => 'verification_gap', 'requirement_ids' => ['BR-001'],
                'description' => 'Refinement needs one more independent check', 'evidence_ids' => [] }
    failed = report(changed, capture(2), 2).merge('result' => 'repair_needed', 'findings' => [finding])
    failed_path = "#{base}/verification/2.json"
    artifacts.write(failed_path, failed)
    expect(artifacts.status).to include('action' => 'repair', 'refines' => baseline)
    expect(interaction.fetch('blocker')).to match(/repair needed/)
    expect { artifacts.write('completion.json', completion(original)) }.to raise_error(error, /current conformant/)

    repair = refinement.merge('responds_to' => { 'report' => failed_path, 'finding_ids' => ['F-001'] })
    expect { artifacts.write("#{base}/implementation/3.json", repair.except('refines')) }
      .to raise_error(error, /refines/)
    fixed = report(ready_candidate(3, repair), capture(3), 3)
    fixed['follow_up'] = [{ 'report' => failed_path, 'finding_id' => 'F-001',
                            'repair' => "#{base}/implementation/3.json", 'evidence_ids' => ['RUN-001'],
                            'status' => 'resolved' }]
    artifacts.write("#{base}/verification/3.json", fixed)
    expect(artifacts.resume).to include('action' => 'record_completion')
    File.write(File.join(store.root, 'build-design.md'),
               "# Build Design\n\n- Source Commit: `#{fixed.dig('source', 'commit')}`\n")
    artifacts.write('completion.json', completion(fixed, 3))
    expect(artifacts.resume).to include('phase' => 'complete', 'action' => 'done')
    display = interaction
    expect(display).to include('current' => 'Completed', 'mode' => 'Complete', 'source' => fixed['source'])
    expect(display).to eq(interaction('status'))
    expect(display.fetch('phases').map { |phase| phase.fetch('state') }.uniq).to eq(['completed'])
    expect(display.fetch('actions')).to include('cw walkthrough', 'Inspect completed artifacts', 'cw design')
    expect(display.fetch('actions')).not_to include('Refine', 'Finish')
    expect(store.record(baseline)).to eq(original)
  end

  it 'routes a proposed contract change after verification back to Design Review' do
    prepare_plan
    artifacts.write("#{base}/verification/1.json", report(ready_candidate, capture))
    defect = approval_fields.merge('phase' => 'verification', 'design_location' => 'Purpose',
                                   'reason' => 'The requested change would hide the selected ID',
                                   'impact' => 'The output contract would change', 'recorded_at' => time,
                                   'evidence' => ["#{base}/verification/1.json"])
    artifacts.write("#{base}/design-defect.json", defect)

    expect(artifacts.resume).to include('phase' => 'design', 'action' => 'revise')
    new_design = artifacts.draft("# New selection\n\nKeep the selected ID internal.\n")
    expect(new_design).to include('version' => 'v2', 'path' => 'versions/v2/v2.md')
    expect(artifacts.resume).to include('phase' => 'design_review', 'action' => 'decide')
    expect(artifacts.approve).to include('supersedes' => "#{base}/design-defect.json")
  end

  it 'starts refinement from the recorded verification when the workspace has already changed' do
    prepare_plan
    baseline = "#{base}/verification/1.json"
    artifacts.write(baseline, report(ready_candidate, capture))
    File.open(File.join(@project, 'spec/example_spec.rb'), 'a') { |file| file.puts('# Local change') }
    expect(artifacts.status).to include('action' => 'refresh_candidate', 'verification' => baseline)

    artifacts.write("#{base}/implementation/2.json",
                    attempt.merge('refines' => baseline, 'source' => candidate_source(2), 'test_runs' => []))
    expect(artifacts.status).to include('action' => 'verify', 'refines' => baseline)
  end

  def policy_command(directory, *args, data: nil)
    cli = File.expand_path('../bin/comprehension-artifacts', __dir__)
    stdin = data ? JSON.generate(data) : ''
    Open3.capture3({ 'CW_PERSONAL_POLICY_DIR' => directory }, RbConfig.ruby, cli, '--project', @project,
                   '--slice', 'example', 'personal-policy', *args, stdin_data: stdin)
  end

  def policy_proposal(directory)
    input = { 'target' => 'policies/implementation.md', 'operation' => 'clarify', 'content' => 'Show important units.' }
    output, stderr, status = policy_command(directory, 'propose', data: input)
    expect(status).to be_success, stderr
    JSON.parse(output)
  end

  it 'keeps policy-only edits independent of a checked candidate and protects in-scope files' do
    prepare_plan
    local = File.join(@project, 'candidate-inputs')
    FileUtils.mkdir_p(File.join(local, 'policies'))
    File.write(File.join(local, 'policies/implementation.md'), 'Show units.')
    git('init', '-q')
    git('add', 'spec/example_spec.rb', 'candidate-inputs')
    git('-c', 'user.name=Fixture', '-c', 'user.email=fixture@example.test', '-c', 'commit.gpgsign=false',
        '-c', 'core.hooksPath=/dev/null', 'commit', '-qm', 'Candidate')
    source = { 'kind' => 'git_commit', 'commit' => git('rev-parse', 'HEAD'), 'scope' => %w[spec/ candidate-inputs/] }
    artifacts.write("#{base}/verification/1.json", report(ready_candidate(source: source), capture))

    Dir.mktmpdir('external-policy') do |directory|
      FileUtils.mkdir_p(File.join(directory, 'policies'))
      File.write(File.join(directory, 'policies/implementation.md'), 'Show units.')
      proposal = policy_proposal(directory)
      _, stderr, status = policy_command(directory, 'apply', proposal.fetch('approval_sha256'))
      expect(status).to be_success, stderr
    end

    input = { 'target' => 'policies/implementation.md', 'operation' => 'clarify', 'content' => 'Show important units.' }
    _, stderr, status = policy_command(local, 'propose', data: input)
    expect(status).not_to be_success
    expect(stderr).to match(/overlaps.*Source Identity/)
    expect(File.read(File.join(local, 'policies/implementation.md'))).to eq('Show units.')
    launcher = File.expand_path('../bin/comprehension-artifacts', __dir__)
    _, stderr, status = Open3.capture3({ 'CW_PERSONAL_POLICY_DIR' => local }, RbConfig.ruby, launcher,
                                       '--project', @project, 'personal-policy', 'init')
    expect(status).not_to be_success
    expect(stderr).to match(/overlaps.*Source Identity/)
    expect(Dir.children(File.join(local, 'policies'))).to eq(['implementation.md'])
    expect(artifacts.status).to include('action' => 'record_completion',
                                        'verification' => "#{base}/verification/1.json")
  end

  it 'uses a prepared acceptance plan revision saved during implementation' do
    prepare_plan
    implementation = "#{base}/implementation/1.json"
    original = "#{base}/test-plans/1.json"
    revision = "#{base}/test-plans/2.json"
    previous_plan = store.record(original)

    File.open(File.join(@project, 'spec/example_spec.rb'), 'a') do |file|
      file.puts('RSpec.describe("selection retry") { it("shows the same ID on retry") { expect("42").to eq("42") } }')
    end
    added = { 'id' => 'AT-002', 'requirement_ids' => ['BR-001'], 'intent' => 'Show the same ID on a retry',
              'tests' => [{ 'path' => 'spec/example_spec.rb', 'case' => 'shows the same ID on retry' }], 'gap' => nil }
    revised = previous_plan.merge('supersedes' => original, 'cases' => previous_plan['cases'] + [added])
    artifacts.write(revision, revised)
    expect(store.record(original)).to eq(previous_plan)

    candidate = attempt.merge('test_plan' => revision, 'summary' => 'Added retry coverage',
                              'test_runs' => [], 'source' => candidate_source(1))
    expect { artifacts.write(implementation, candidate.merge('test_plan' => original)) }
      .to raise_error(error, /latest requirements and test plan/)
    expect(artifacts.write(implementation, candidate)).to include('test_plan' => revision)
    expect(artifacts.resume).to include('action' => 'verify', 'test_plan' => revision)
  end

  it 'stores a failing command exit code and rejects unproven verification' do
    prepare_plan
    candidate = ready_candidate
    run = capture(1, [RbConfig.ruby, '-e', 'warn "actual command failed"; exit 7'])
    expect(run).to include('exit_code' => 7, 'skipped' => nil)
    expect(store.record("#{run['output']}.run.json")).to eq(run)
    expect(store.read(run['output'])).to include('actual command failed')
    expect { artifacts.write("#{base}/verification/1.json", report(candidate, run)) }
      .to raise_error(error, /verified status requires passing evidence/)
  end

  it 'does not count a pending RSpec example as passing evidence' do
    prepare_plan
    File.write(File.join(@project, 'spec/example_spec.rb'), <<~RUBY)
      RSpec.describe "selection" do
        it "shows the ID"
      end
    RUBY
    candidate = ready_candidate
    run = capture
    expect(run).to include('exit_code' => 0, 'passed' => 0, 'failed' => 0, 'skipped' => 1)
    expect { artifacts.write("#{base}/verification/1.json", report(candidate, run)) }
      .to raise_error(error, /verified status requires passing evidence/)
  end

  it 'records a block and can recover from its saved resolution in a new process' do
    prepare_plan
    candidate = ready_candidate
    original = report(candidate, capture)
    original['result'] = 'unresolved'
    original['findings'] = [{ 'id' => 'F-001', 'category' => 'unresolved', 'requirement_ids' => ['BR-001'],
                              'description' => 'Need the environment setting', 'evidence_ids' => [] }]
    report_path = "#{base}/verification/1.json"
    artifacts.write(report_path, original)
    expect(artifacts.status).to include('phase' => 'blocked', 'action' => 'record_block')

    path = 'blocks/1.json'
    block = {
      'slice_id' => 'example', 'version' => 'v1', 'phase' => 'verification', 'reason' => 'Unknown test environment',
      'attempts' => ['Ran the example'], 'evidence' => [report_path], 'needed' => 'Confirm the runtime setting',
      'recorded_at' => time, 'resolved_at' => nil
    }
    artifacts.write(path, block)
    restored = described_class.new(@project, 'example')
    expect(restored.status).to include('action' => 'resolve_block', 'block' => path)
    expect(interaction).to include('current' => 'Blocked', 'mode' => 'Human Decision',
                                   'blocker' => 'Unknown test environment Confirm the runtime setting')
    expect(interaction).to eq(interaction('status'))
    restored.write(path, block.merge('resolved_at' => time, 'resolution' => 'The user confirmed the runtime setting.'))
    expect(restored.status).to include('action' => 'repair_after_block', 'block_resolution' => path)
    repair = { 'report' => report_path, 'finding_ids' => ['F-001'], 'block_resolution' => path }
    ready_candidate(2, attempt.merge('responds_to' => repair))
    expect(restored.status).to include('action' => 'verify', 'implementation' => "#{base}/implementation/2.json")
  end

  it 'accepts only one of two concurrent decisions for the same review' do
    present
    workers = [
      ->(isolated) { isolated.approve('human_response' => 'Approve') },
      ->(isolated) { isolated.feedback('feedback' => 'Needs work') }
    ].map do |action|
      Thread.new do
        action.call(described_class.new(@project, 'example'))
      rescue ComprehensionWorkflow::ArtifactError => e
        e.message
      end
    end
    outcomes = workers.map(&:value)
    expect(outcomes.grep(Hash).size).to eq(1)
    expect(outcomes.grep(String)).to eq(['the saved decision cannot be changed'])
    expect(store.record("#{base}/decision.json")).to eq(outcomes.grep(Hash).first)
  end

  it 'retains a finding through a repair and requires fresh evidence to close it' do
    prepare_plan
    candidate = ready_candidate
    run = capture
    first = report(candidate, run)
    first['result'] = 'repair_needed'
    first['findings'] = [{ 'id' => 'F-001', 'category' => 'verification_gap', 'requirement_ids' => ['BR-001'],
                           'description' => 'Need an additional check', 'evidence_ids' => [] }]
    artifacts.write("#{base}/verification/1.json", first)
    expect(artifacts.status).to include('action' => 'repair')
    repair = attempt.merge('responds_to' => { 'report' => "#{base}/verification/1.json", 'finding_ids' => ['F-001'] })
    repaired = ready_candidate(2, repair)
    second = report(repaired, capture(2), 2)
    expect { artifacts.write("#{base}/verification/2.json", second) }.to raise_error(error, /earlier findings/)
    second['follow_up'] = [{ 'report' => "#{base}/verification/1.json", 'finding_id' => 'F-001',
                             'repair' => "#{base}/implementation/2.json", 'evidence_ids' => ['RUN-001'],
                             'status' => 'resolved' }]
    artifacts.write("#{base}/verification/2.json", second)
    expect(artifacts.status).to include('action' => 'record_completion',
                                        'verification' => "#{base}/verification/2.json")
  end

  it 'rejects traversal and symlinks in artifact paths' do
    present
    File.symlink(@project, store.path("#{base}/verification"))
    expect { artifacts.evidence("#{base}/verification/1/output.txt", 'data') }.to raise_error(error, /Symlink/)
    expect { artifacts.write('../elsewhere.json', {}) }.to raise_error(error, /unsupported/)
  end

  it 'reports history without slice metadata and resumes when the original file is restored' do
    save_requirements
    metadata = store.read('slice.json')
    File.unlink(store.path('slice.json'))

    expect { artifacts.status }.to raise_error(error, /integrity.*slice\.json/i)
    expect { initialize_slice }.to raise_error(error, /integrity.*slice\.json/i)
    expect(store).not_to be_exist('slice.json')
    File.binwrite(store.path('slice.json'), metadata)
    expect(artifacts.status).to include('action' => 'prepare')
  end

  it 'protects requirements from being rebound to a replacement decision' do
    save_requirements
    path = "#{base}/decision.json"
    original = store.read(path)
    File.unlink(store.path(path))

    expect { artifacts.status }.to raise_error(error, /integrity.*decision\.json/i)
    expect { artifacts.approve('human_response' => 'Different approval') }
      .to raise_error(error, /integrity.*decision\.json/i)
    expect(store).not_to be_exist(path)
    File.binwrite(store.path(path), original)
    expect(artifacts.status).to include('action' => 'prepare')
  end

  it 'fails resume for an absent slice and rejects creation with an existing ID' do
    cli = File.expand_path('../bin/comprehension-artifacts', __dir__)
    prefix = [RbConfig.ruby, cli, '--project', @project, '--slice', 'example']
    output, status = Open3.capture2e(*prefix, 'resume')
    expect(status).not_to be_success
    expect(output).to match(/slice.*does not exist/i)

    record = { 'slice_id' => 'example', 'title' => 'Example', 'goal' => 'Show an ID',
               'scope' => 'Selection output', 'created_at' => time }
    _, created = Open3.capture2e(*prefix, 'create', '-', stdin_data: JSON.generate(record))
    expect(created).to be_success
    duplicate, rejected = Open3.capture2e(*prefix, 'create', '-', stdin_data: JSON.generate(record))
    expect(rejected).not_to be_success
    expect(duplicate).to match(/already exists/i)
    resumed, success = Open3.capture2e(*prefix, 'resume')
    expect(success).to be_success
    expect(JSON.parse(resumed)).to include('action' => 'draft')
  end

  it 'refuses new evidence and commands for a completed slice while keeping status readable' do
    prepare_plan
    candidate = ready_candidate
    verification = report(candidate, capture)
    artifacts.write("#{base}/verification/1.json", verification)
    File.write(File.join(store.root, 'build-design.md'),
               "# Build Design\n\n- Source Commit: `#{candidate.dig('source', 'commit')}`\n")
    receipt = completion(verification)
    artifacts.write('completion.json', receipt)

    expect { capture(2) }.to raise_error(error, /completed slice is closed/i)
    expect { artifacts.evidence("#{base}/verification/2/check.txt", 'Extra') }
      .to raise_error(error, /completed slice is closed/i)
    expect(store).not_to be_exist("#{base}/verification/2")
    expect(artifacts.write('completion.json', receipt)).to eq(receipt)
    expect(artifacts.status).to include('phase' => 'complete')
  end

  it 'cannot reuse a passing capture after changing the source candidate' do
    prepare_plan
    ready_candidate
    run = capture
    File.write(File.join(@project, 'spec/example_spec.rb'), <<~RUBY)
      RSpec.describe "selection" do
        it("shows the ID") { expect("broken").to eq("42") }
      end
    RUBY
    expect(artifacts.status).to include('action' => 'refresh_candidate')
    candidate = ready_candidate(2)

    expect { capture }.to raise_error(error, /source|candidate/i)
    stale_report = report(candidate, run, 2)
    expect { artifacts.write("#{base}/verification/1.json", stale_report) }
      .to raise_error(error, /source|candidate/i)
    stale_report['test_runs'] = []
    stale_report['checks'] = [{ 'id' => 'CHK-001', 'description' => 'Old log',
                                'result' => 'passed', 'evidence' => run['output'] }]
    stale_report['requirements_results'].first['evidence_ids'] = ['CHK-001']
    expect { artifacts.write("#{base}/verification/1.json", stale_report) }
      .to raise_error(error, /evidence source/)
    expect { artifacts.write('completion.json', completion(stale_report)) }.to raise_error(error)
    expect(store).not_to be_exist('completion.json')
    fresh = ComprehensionWorkflow::Implementation::CommandCapture.new(store).run(
      "#{base}/verification/1/fresh.log", 'RUN-002', '.', [RbConfig.ruby, '-S', 'rspec', 'spec/example_spec.rb']
    )
    expect(fresh).to include('source' => candidate['source'], 'failed' => 1)
  end

  it 'requires a current build-design.md before completion and reports pending, stale, and current states' do
    prepare_plan
    candidate = ready_candidate
    expect(artifacts.status).not_to have_key('build_design')

    verified = report(candidate, capture(1))
    artifacts.write("#{base}/verification/1.json", verified)

    pending = artifacts.status.fetch('build_design')
    expect(pending).to include('status' => 'pending', 'hint' => /build-design\.md/)
    expect(interaction.fetch('build_design')).to eq(pending)
    expect { artifacts.write('completion.json', completion(verified)) }
      .to raise_error(error, /build-design\.md is required before completion/)

    build_design_path = File.join(store.root, 'build-design.md')
    File.write(build_design_path, "# Build Design\n\n- Source Commit SHA: #{'0' * 40}\n")
    expect(artifacts.status.fetch('build_design')).to include('status' => 'stale', 'path' => 'build-design.md')
    expect { artifacts.write('completion.json', completion(verified)) }
      .to raise_error(error, /Source Commit must match/)

    commit = candidate.dig('source', 'commit')
    File.write(build_design_path, "# Build Design\n\n- Source Commit SHA: `#{commit}`\n")
    expect(artifacts.status.fetch('build_design')).to eq('status' => 'current', 'path' => 'build-design.md')

    artifacts.write('completion.json', completion(verified))
    expect(artifacts.status).to include('action' => 'done')
    expect(artifacts.status).not_to have_key('build_design')
  end

  it 'directs implementation captures to commit-source and rejects in_progress records' do
    prepare_plan
    in_progress = attempt.merge('status' => 'in_progress', 'source' => candidate_source(1), 'test_runs' => [])
    expect { artifacts.write("#{base}/implementation/1.json", in_progress) }
      .to raise_error(error, /ready_for_verification/)
    runner = ComprehensionWorkflow::Implementation::CommandCapture.new(store)
    expect { runner.run("#{base}/implementation/1/run.log", 'RUN-001', '.', [RbConfig.ruby, '-e', 'exit 0']) }
      .to raise_error(error, /commit-source/)
  end

  it 'accepts optional structural_decisions on implementation records and rejects malformed entries' do
    prepare_plan
    checks = ComprehensionWorkflow::RecordChecks.new(store)
    decisions = ['Extracted BatchRunner to isolate retry state',
                 { 'unit' => 'BatchRunner', 'why' => 'Isolate retry state' }]

    expect { ready_candidate(1, attempt.merge('structural_decisions' => 'bad')) }
      .to raise_error(error, /structural_decisions/)
    expect { ready_candidate(1, attempt.merge('structural_decisions' => [''])) }
      .to raise_error(error, /structural_decisions/)

    expect { ready_candidate(1, attempt.merge('structural_decisions' => decisions)) }.not_to raise_error
    expect(store.record("#{base}/implementation/1.json")).to include('structural_decisions' => decisions)

    empty_decisions = store.record("#{base}/implementation/1.json").merge('structural_decisions' => [])
    expect(checks.check("#{base}/implementation/1.json", candidate: empty_decisions))
      .to include('structural_decisions' => [])
  end

  it 'preserves setup failure details when a verification suite fails before running any examples' do
    prepare_plan
    File.write(File.join(@project, 'spec/example_spec.rb'), "require 'missing_selection_fixture'\n")
    ready_candidate
    command = [RbConfig.ruby, '-S', 'rspec', 'spec/example_spec.rb']
    output = "#{base}/verification/1/setup.log"
    run = ComprehensionWorkflow::Implementation::CommandCapture.new(store).run(output, 'RUN-001', '.', command)

    expect(run.fetch('exit_code')).not_to eq(0)
    expect(store.read(output)).to include('LoadError', 'missing_selection_fixture', '0 examples')
    expect(run.fetch('failed').to_i).to eq(0)
  end

  it 'rejects an execution condition change or a source change during a capture' do
    prepare_plan
    ready_candidate
    run = capture
    with_environment('CW_TEST_EXECUTION_CONDITION', 'changed') do
      expect { capture }.to raise_error(error, /execution context/)
    end
    expect(capture).to eq(run)

    output = "#{base}/verification/1/changes-source.log"
    command = [RbConfig.ruby, '-e', 'File.write("spec/example_spec.rb", "changed during capture")']
    runner = ComprehensionWorkflow::Implementation::CommandCapture.new(store)
    expect { runner.run(output, 'RUN-002', '.', command) }.to raise_error(error, /current workspace/)
    expect(store).not_to be_exist(output)
    expect(store).not_to be_exist("#{output}.run.json")
  end

  def with_environment(key, value)
    original = ENV.fetch(key, nil)
    ENV[key] = value
    yield
  ensure
    ENV[key] = original
  end

  it 'rejects a missing explicit reference without a sequence index' do
    prepare_plan
    candidate = ready_candidate
    result = report(candidate, capture)
    artifacts.write("#{base}/verification/1.json", result)
    File.unlink(store.path('.sequence-index.json'))
    path = "#{base}/implementation/1.json"
    original = store.read(path)
    File.unlink(store.path(path))

    expect { artifacts.resume }.to raise_error(error, %r{integrity.*implementation/1\.json}i)
    File.binwrite(store.path(path), original)
    expect(artifacts.resume).to include('action' => 'record_completion')
  end

  it 'rejects a verification report with fields outside the current contract' do
    prepare_plan
    result = report(ready_candidate, capture)
    path = "#{base}/verification/1.json"

    expect { artifacts.write(path, result.merge('target_coverage' => {})) }
      .to raise_error(error, /unsupported fields: target_coverage/)
    expect(store).not_to be_exist(path)
    expect(artifacts.status).to include('action' => 'verify')
  end

  it 'requires source-bound command evidence when reading a saved report' do
    prepare_plan
    candidate = ready_candidate
    run = capture
    unbound = run.except('execution_sha256')
    path = "#{base}/verification/1.json"
    artifacts.write(path, report(candidate, run))
    File.write(store.path(path), JSON.generate(report(candidate, unbound)))
    File.write(store.path("#{run.fetch('output')}.run.json"), JSON.generate(unbound))

    expect { artifacts.resume }.to raise_error(error, /capture has no source binding/)
  end

  it 'requires the original output when a saved capture references a missing log' do
    prepare_plan
    ready_candidate
    output = capture.fetch('output')
    original = store.read(output)
    File.unlink(store.path(output))

    expect { artifacts.resume }.to raise_error(error, /integrity.*run\.log/i)
    File.binwrite(store.path(output), original)
    expect(artifacts.resume).to include('action' => 'verify')
  end

  it 'keeps source-bound captures tied to the actual Git commit' do
    prepare_plan
    git('init', '-q')
    git('add', 'spec/example_spec.rb')
    git('-c', 'user.name=Artifact Test', '-c', 'user.email=test@example.test', '-c', 'commit.gpgsign=false',
        '-c', 'core.hooksPath=/dev/null', 'commit', '-qm', 'Fixture')
    candidate = ready_candidate(source: { 'kind' => 'git_commit', 'commit' => git('rev-parse', 'HEAD'),
                                          'scope' => ['spec/'] })
    run = capture
    expect(run).to include('source' => candidate['source'], 'exit_code' => 0)
    File.write(File.join(@project, 'spec/example_spec.rb'), 'changed')
    expect { capture }.to raise_error(error, /source.*current workspace/)
  end

  context 'with the Git commit gate' do
    let(:gate) { ComprehensionWorkflow::Implementation::CommitGate.new(artifacts) }
    let(:test_file) { 'spec/example_spec.rb' }
    let(:command) { [RbConfig.ruby, '-S', 'rspec', test_file] }
    let(:input) do
      { 'paths' => [test_file], 'scope' => ['spec/'], 'message' => 'Implement selection output',
        'test_commands' => [command] }
    end

    before do
      init_git_repo
      File.write(File.join(@project, 'notes'), 'base')
      git('add', 'notes')
      git('commit', '-qm', 'Notes base')
      git('config', 'core.hooksPath', '.git/hooks')
      prepare_plan
    end

    def commit_source
      cli = File.expand_path('../bin/comprehension-artifacts', __dir__)
      stdout, stderr, status = Open3.capture3(RbConfig.ruby, cli, '--project', @project, '--slice', 'example',
                                              'commit-source', stdin_data: JSON.generate(input))
      raise stderr unless status.success?

      JSON.parse(stdout)
    end

    it 'tests and commits only selected files, then verifies the pinned candidate and detects drift' do
      refs = git('for-each-ref', '--format=%(refname):%(objectname)')
      File.write(File.join(@project, 'notes'), 'unrelated working edit')
      committed = commit_source
      source = committed.fetch('source')
      test_runs = committed.fetch('test_runs')
      expect(source).to eq('kind' => 'git_commit', 'scope' => ['spec/'], 'commit' => git('rev-parse', 'HEAD'))
      expect(test_runs.first).to include('id' => 'RUN-001', 'exit_code' => 0, 'passed' => 1, 'source' => source)
      expect(git('diff-tree', '--no-commit-id', '--name-only', '-r', 'HEAD')).to eq(test_file)
      expect(git('show', 'HEAD:notes')).to eq('base')
      expect(File.read(File.join(@project, 'notes'))).to eq('unrelated working edit')
      expect(git('for-each-ref', '--format=%(refname):%(objectname)').lines.grep_v(%r{feat/implementation}))
        .to eq(refs.lines.grep_v(%r{feat/implementation}))

      candidate = ready_candidate(source:, test_runs:)
      verification = capture
      expect(verification).to include('source' => source, 'exit_code' => 0, 'passed' => 1)
      artifacts.write("#{base}/verification/1.json", report(candidate, verification))
      expect(artifacts.status).to include('action' => 'record_completion')

      File.write(File.join(@project, test_file), 'drift')
      expect(artifacts.status).to include('action' => 'refresh_candidate')
      expect { capture }.to raise_error(error, /source.*current workspace/)
    end

    it 'preserves unrelated staged and unstaged versions and raises on unsafe index' do
      head = git('rev-parse', 'HEAD')
      File.write(File.join(@project, 'notes'), 'staged')
      git('add', 'notes')
      File.write(File.join(@project, 'notes'), 'unstaged')

      expect { gate.run(input) }.to raise_error(error, /Unrelated staged/)
      expect(git('rev-parse', 'HEAD')).to eq(head)
      expect(git('show', ':notes')).to eq('staged')
      expect(File.read(File.join(@project, 'notes'))).to eq('unstaged')
    end

    it 'leaves HEAD, index, and logs clean when required tests fail or modify the candidate' do
      head = git('rev-parse', 'HEAD')
      input['test_commands'] = [[RbConfig.ruby, '-e', 'exit 1']]
      expect { gate.run(input) }.to raise_error(error, /Required test command failed/)
      input['test_commands'] = [[RbConfig.ruby, '-e', "File.write('#{test_file}', 'changed')"]]
      expect { gate.run(input) }.to raise_error(error, /Candidate files changed/)
      expect(git('rev-parse', 'HEAD')).to eq(head)
      expect(git('diff', '--cached', '--name-only')).to be_empty
      expect(store.persisted_paths.grep(/run-/)).to be_empty
    end

    it 'honors a rejecting commit hook and leaves no orphaned logs' do
      hook = File.join(@project, '.git/hooks/pre-commit')
      File.write(hook, "#!/bin/sh\necho 'fixture rejected commit' >&2\nexit 1\n")
      File.chmod(0o755, hook)
      head = git('rev-parse', 'HEAD')
      expect { gate.run(input) }.to raise_error(error, /fixture rejected commit/)
      expect(git('rev-parse', 'HEAD')).to eq(head)
      expect(artifacts.status).to include('action' => 'implement')
      expect(store.persisted_paths.grep(/run-/)).to be_empty
    end

    it 'withholds the identity when a hook changes the committed tree' do
      hook = File.join(@project, '.git/hooks/pre-commit')
      File.write(hook, "#!/bin/sh\necho hook-change > notes\ngit add -- notes\n")
      File.chmod(0o755, hook)

      expect { gate.run(input) }.to raise_error(error, /created commit differs/)
      expect(git('show', 'HEAD:notes')).to eq('hook-change')
      expect(store).not_to be_exist("#{base}/implementation/1.json")
    end

    it 'rejects ignored paths and non-slice branches' do
      File.write(File.join(@project, '.git/info/exclude'), "#{test_file}\n")
      expect { gate.run(input) }.to raise_error(error, /ignored/)
      git('switch', '-qc', 'other-branch')
      expect { gate.run(input) }.to raise_error(error, /slice branch/)
    end
  end

  def git(*args)
    output, status = Open3.capture2e('git', '-C', @project, *args)
    raise output unless status.success?

    output.strip
  end
end
