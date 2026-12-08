# frozen_string_literal: true

require 'tmpdir'
require 'cgi'
require 'net/http'
require 'timeout'
require_relative '../lib/comprehension_workflow/completion_review'
require_relative '../lib/comprehension_workflow/artifacts'
require_relative '../lib/comprehension_workflow/comprehension_delivery'
require_relative 'support/prepare_typed_focus_review'

RSpec.describe ComprehensionWorkflow::ComprehensionDelivery do
  let(:artifacts) { ComprehensionWorkflow::Artifacts.new(@project, 'explanations') }
  let(:store) { artifacts.store }
  let(:exchange) { ComprehensionWorkflow::FocusExchange.new(artifacts) }
  let(:delivery) { described_class.new(artifacts) }
  let(:base) { 'versions/v1.0' }
  let(:time) { '2026-11-26T00:00:00Z' }
  let(:source_path) { 'subject.rb' }
  let(:choices) { [] }

  around do |example|
    Dir.mktmpdir do |project|
      @project = project
      example.run
    end
  end

  before do
    markdown = File.read(File.join(__dir__, 'fixtures/typed_review_focus/checked_review.md'))
    artifacts.create('slice_id' => 'explanations', 'title' => 'Attempt explanations', 'goal' => 'Prove delivery',
                     'scope' => 'One explained attempt', 'created_at' => time)
    @design = artifacts.draft('v1.0', markdown)
    @review = artifacts.review('v1.0')
    @input = PrepareTypedFocusReview.assessment_input(artifacts, @design)
  end

  def design_args = @design.values_at('version', 'sha256')
  def attempt_path(number = 1) = "#{base}/implementation/#{number}.json"

  def pick(id, level, type = 'logical_block')
    { 'target_type' => type, 'target_id' => id, 'level' => level }
  end

  def select_focus(overrides = choices)
    exchange.prepare(*design_args, @input)
    identity = artifacts.focus_context(@input).to_h.slice('design', 'policy_sha256', 'basis_sha256')
    exchange.import(identity.merge('schema_version' => 1, 'overrides' => overrides))
  end

  def approve
    policy = @review.dig('policy_snapshot', 'sha256')
    artifacts.decision(*design_args, 'approve', 'human_response' => 'Approved test fixture', 'policy_sha256' => policy)
  end

  def prepare_tests
    approve
    requirement = { 'id' => 'BR-001', 'description' => 'Return the result', 'design_location' => 'Purpose' }
    requirements = approved.merge('recorded_at' => time, 'requirements' => [requirement])
    artifacts.write("#{base}/requirements/1.json", requirements)
    plan = approved.merge('requirements' => "#{base}/requirements/1.json", 'intents_recorded_at' => time,
                          'prepared_at' => nil, 'cases' => [
                            { 'id' => 'AT-001', 'requirement_ids' => ['BR-001'], 'intent' => 'Inspect source',
                              'tests' => [], 'gap' => { 'reason' => 'Manual check in this fixture',
                                                        'planned_check' => 'Inspect the candidate source' } }
                          ])
    artifacts.write("#{base}/test-plans/1.json", plan)
    artifacts.write("#{base}/test-plans/1.json", plan.merge('prepared_at' => time))
  end

  def approved
    { 'design' => @design, 'approval' => "#{base}/decision.json" }
  end

  def source_for(number, locked: false)
    bytes = if locked
              "REVIEW_LOCK = Mutex.new\ndef subject\n  REVIEW_LOCK.synchronize { #{number} }\nend\n"
            else
              "def subject\n  #{number}\nend\n"
            end
    File.binwrite(File.join(@project, source_path), bytes)
    snapshot = "snapshot-#{number}.rb"
    File.binwrite(File.join(@project, snapshot), bytes)
    sha = Digest::SHA256.hexdigest(bytes)
    { 'kind' => 'file_manifest', 'scope' => [source_path], 'files' => [{ 'path' => source_path, 'sha256' => sha }],
      'snapshot' => { 'path' => snapshot, 'sha256' => sha, 'restore' => "Copy #{snapshot} to #{source_path}" } }
  end

  def ready(number = 1, explain: false, prior: nil, source: nil)
    path = attempt_path(number)
    start = approved.merge('requirements' => "#{base}/requirements/1.json", 'test_plan' => "#{base}/test-plans/1.json",
                           'started_at' => time, 'status' => 'in_progress')
    start['responds_to'] = { 'report' => prior, 'finding_ids' => ['F-001'] } if prior
    artifacts.write(path, start)
    source ||= source_for(number)
    candidate = start.merge('status' => 'ready_for_verification', 'recorded_at' => time, 'summary' => 'Candidate',
                            'changes' => [source_path], 'test_runs' => [], 'source' => source)
    candidate['comprehension'] = yield(source) if explain
    artifacts.write(path, candidate)
  end

  def explanation(source, number: 1)
    path = attempt_path(number)
    markdown = "# Explanation\n\n## shared-context\n\nCandidate returns #{number}.\n"
    artifact = artifacts.evidence("#{path.delete_suffix('.json')}/explanation.md", markdown)
    focus = exchange.read(*design_args)
    selection = focus.fetch('selection')
    targets = focus.fetch('effective_focus').filter_map do |target|
      next unless %w[summary walkthrough].include?(target['level'])

      digest = Digest::SHA256.file(File.join(@project, source_path)).hexdigest
      range = { 'path' => source_path, 'start_line' => 1, 'end_line' => 3, 'sha256' => digest }
      target.slice('target_type', 'target_id', 'level').merge('section' => 'shared-context', 'source_ranges' => [range])
    end
    { 'implementation' => path, 'source_sha256' => ComprehensionWorkflow::PolicySnapshot.digest(source),
      'selection' => { 'path' => selection.fetch('path'), 'sha256' => selection.dig('record', 'selection_sha256') },
      'artifact' => artifact, 'targets' => targets }
  end

  def report(candidate, number: 1, failed: false, explain: true, prior: nil)
    check = { 'id' => 'CHECK-001', 'description' => 'Inspect observed result', 'result' => failed ? 'failed' : 'passed',
              'source_location' => { 'path' => source_path, 'line' => 2 } }
    value = candidate.slice('design', 'approval', 'requirements', 'test_plan', 'source').merge(
      'implementation' => attempt_path(number), 'verifier' => 'fixture-independent', 'recorded_at' => time,
      'design_review' => 'Inspect the behavior in the approved design', 'environment' => RUBY_DESCRIPTION,
      'checks' => [check], 'test_runs' => [], 'result' => failed ? 'repair_needed' : 'conformant',
      'requirements_results' => [{ 'requirement_id' => 'BR-001', 'status' => failed ? 'failed' : 'verified',
                                   'evidence_ids' => ['CHECK-001'], 'summary' => 'Read the result' }]
    )
    value['findings'] = failed ? [finding] : []
    value['follow_up'] = prior ? [follow_up(number, prior)] : []
    value['comprehension_review'] = reviewed(candidate.fetch('comprehension')) if explain
    yield value if block_given?
    artifacts.write("#{base}/verification/#{number}.json", value)
  end

  def finding
    { 'id' => 'F-001', 'category' => 'implementation_drift', 'description' => 'Unexpected result',
      'requirement_ids' => ['BR-001'], 'evidence_ids' => ['CHECK-001'] }
  end

  def follow_up(number, prior)
    { 'report' => prior, 'finding_id' => 'F-001', 'repair' => attempt_path(number),
      'status' => 'resolved', 'evidence_ids' => ['CHECK-001'] }
  end

  def reviewed(mapping)
    checks = mapping.fetch('targets').map do |entry|
      entry.slice('target_type', 'target_id', 'level').merge('result' => 'passed', 'note' => 'Checked candidate',
                                                             'evidence_ids' => ['CHECK-001'])
    end
    result = { 'artifact_sha256' => mapping.dig('artifact', 'sha256'), 'targets' => checks }
    result['code_aligned_sha256'] = mapping.dig('code_aligned', 'sha256') if mapping['code_aligned']
    result
  end

  def result = delivery.read(*design_args)
  def explanation_status = result.fetch('comprehension_delivery').fetch('status')
  def target(id) = result.dig('comprehension_delivery', 'targets').find { |row| row['target_id'] == id }

  it 'handles no imported Selection and a legacy ready attempt without adding an engineering gate' do
    prepare_tests
    candidate = ready
    report(candidate, explain: false)
    expect(result).to include('functional_conformance' => 'conformant')
    expect(explanation_status).to eq('no_valid_focus')
    expect(artifacts.status).to include('action' => 'record_completion')
  end

  it 'reports pending conformance for a changed workspace while retaining the saved historical report' do
    prepare_tests
    report(ready, explain: false)
    File.write(File.join(@project, source_path), "def subject\n  2\nend\n")

    expect(result).to include('functional_conformance' => 'pending', 'verification' => "#{base}/verification/1.json")
    expect(store.record("#{base}/verification/1.json")).to include('result' => 'conformant')
    expect(artifacts.status).to include('action' => 'refresh_candidate')
  end

  it 'uses explicit empty overrides, leaves unrated Blocks unselected and retains partial Rationale levels' do
    select_focus
    prepare_tests
    candidate = ready
    report(candidate, explain: false)
    expect(result.dig('comprehension_delivery', 'focus_state')).to eq('empty_overrides')
    expect(target('BLOCK-002')).to include('level' => nil, 'status' => 'unselected')
    expect(target('RATIONALE-003')).to include('level' => 'summary', 'status' => 'missing')
    expect(result['functional_conformance']).to eq('conformant')
  end

  it 'checks Summary and Walkthrough independently even when they share one section' do
    selection = select_focus([pick('BLOCK-002', 'agent_managed'),
                              pick('RATIONALE-001', 'summary', 'design_rationale')])
    expect(selection.dig('record', 'overrides').length).to eq(2)
    prepare_tests
    candidate = ready(explain: true) { |source| explanation(source) }
    report(candidate)
    expect(explanation_status).to eq('delivered')
    expect(target('BLOCK-003')).to include('level' => 'walkthrough', 'section' => 'shared-context',
                                           'status' => 'delivered', 'evidence_ids' => ['CHECK-001'])
    expect(target('RATIONALE-001')).to include('level' => 'summary', 'section' => 'shared-context',
                                               'status' => 'delivered')
    expect(target('BLOCK-002')).to include('status' => 'not_required')
    expect(store.record("#{base}/verification/1.json").fetch('requirements_results').first['status']).to eq('verified')
  end

  it 'keeps a conformant result when a requested explanation is missing' do
    select_focus([pick('BLOCK-002', 'agent_managed')])
    prepare_tests
    candidate = ready
    verification = report(candidate, explain: false)
    completion = verification.slice('design', 'approval', 'requirements', 'test_plan', 'implementation')
                             .merge('status' => 'complete', 'completed_at' => time,
                                    'verification' => "#{base}/verification/1.json")
    artifacts.write('completion.json', completion)
    expect(result).to include('functional_conformance' => 'conformant', 'implementation' => attempt_path)
    expect(explanation_status).to eq('missing')
  end

  it 'flags incorrect source digests without changing functional results' do
    select_focus([pick('BLOCK-002', 'agent_managed')])
    prepare_tests
    candidate = ready(explain: true) do |source|
      value = explanation(source)
      value.fetch('targets').each { |entry| entry.fetch('source_ranges').first['sha256'] = '0' * 64 }
      value
    end
    report(candidate)
    expect(result['functional_conformance']).to eq('conformant')
    expect(explanation_status).to eq('stale')
    expect(target('BLOCK-003').fetch('gap')).to include('Source digest')
  end

  it 'reads the pinned Git blob even if the current workspace changed after verification' do
    select_focus([pick('BLOCK-002', 'agent_managed')])
    prepare_tests
    source_for(1)
    git('init', '-q')
    git('add', source_path)
    git('-c', 'user.name=Fixture', '-c', 'user.email=fixture@example.test',
        '-c', 'commit.gpgsign=false', 'commit', '-qm', 'Candidate')
    source = { 'kind' => 'git_commit', 'commit' => git('rev-parse', 'HEAD').strip, 'scope' => [source_path] }
    candidate = ready(explain: true, source: source) do |identity|
      mapping = explanation(identity)
      bytes = JSON.generate(aligned_payload(mapping))
      mapping.merge('code_aligned' => artifacts.evidence("#{base}/implementation/1/code-aligned.json", bytes))
    end
    complete(report(candidate))
    File.write(File.join(@project, source_path), "unrelated workspace change\n")
    expect(explanation_status).to eq('delivered')
    range = candidate.dig('comprehension', 'targets', 0, 'source_ranges', 0)
    expect(ComprehensionWorkflow::AttemptSource.new(store, source).excerpt(range)).to eq("def subject\n  1\nend\n")
    html = ComprehensionWorkflow::CompletionReview.new(artifacts).html(*design_args)
    expect(html).to include('subject', 'Return the literal value.')
    expect(html).not_to include('unrelated workspace change')
  end

  it 'reports None-only Focus separately from missing Focus and still verifies all requirements' do
    initial = artifacts.focus_context(@input).to_h.fetch('targets')
    levels = initial.map { |row| pick(row.fetch('target_id'), 'agent_managed', row.fetch('target_type')) }
    select_focus(levels)
    prepare_tests
    candidate = ready
    report(candidate, explain: false)
    expect(result.fetch('functional_conformance')).to eq('conformant')
    expect(explanation_status).to eq('not_required')
  end

  it 'does not inherit explanation results from a previous attempt during repair' do
    select_focus([pick('BLOCK-002', 'agent_managed')])
    prepare_tests
    candidate = ready(explain: true) { |source| explanation(source) }
    report(candidate, failed: true)
    expect(result['functional_conformance']).to eq('repair_needed')
    expect(explanation_status).to eq('delivered')

    repair = ready(2, explain: true, prior: "#{base}/verification/1.json") { candidate.fetch('comprehension') }
    expect(result).to include('implementation' => attempt_path(2), 'verification' => nil)
    expect(explanation_status).to eq('stale')
    report(repair, number: 2, explain: false, prior: "#{base}/verification/1.json")
    expect(result['functional_conformance']).to eq('conformant')
    expect(target('BLOCK-003').fetch('gap')).to include('different Implementation Attempt')
  end

  it 'reports an inactive selection without manufacturing defaults' do
    select_focus
    changed = Marshal.load(Marshal.dump(@input))
    changed['blocks']['BLOCK-002']['needs_context'].first['reason'] = 'Fresh evidence question'
    exchange.prepare(*design_args, changed)
    approve
    expect(result.dig('comprehension_delivery', 'focus_state')).to eq('stale')
    expect(explanation_status).to eq('no_valid_focus')
  end

  def git(*args)
    output, error_output, status = Open3.capture3('git', '-C', @project, *args)
    raise error_output unless status.success?

    output
  end

  def archive_source
    source = source_for(1)
    snapshot = source.fetch('snapshot')
    original = File.binread(File.join(@project, snapshot.fetch('path')))
    path = File.join(@project, 'snapshot.tar.gz')
    Zlib::GzipWriter.open(path) do |writer|
      tar = StringIO.new
      Gem::Package::TarWriter.new(tar) do |archive|
        archive.add_file_simple(source_path, 0o644, original.bytesize) { |entry| entry.write(original) }
      end
      writer.write(tar.string)
    end
    source.merge('snapshot' => { 'path' => 'snapshot.tar.gz', 'sha256' => Digest::SHA256.file(path).hexdigest,
                                 'restore' => 'tar xzf snapshot.tar.gz' })
  end

  def aligned_payload(mapping)
    targets = mapping.fetch('targets').map do |entry|
      entry.slice('target_type', 'target_id', 'level', 'source_ranges').merge(
        'overview' => 'Returns 1 <script>literal teaching text</script>',
        'notes' => [{ 'path' => source_path, 'line' => 2, 'text' => 'Return the literal value.' }],
        'evidence' => [{ 'record' => "#{base}/verification/1.json", 'id' => 'CHECK-001' }],
        'example' => { 'kind' => 'illustrative', 'steps' => ['Call subject.', 'Returns 1.'] }
      )
    end
    mapping.slice('implementation', 'source_sha256').merge('schema_version' => 1, 'design' => @design,
                                                           'selection_sha256' => mapping.dig('selection', 'sha256'),
                                                           'targets' => targets)
  end

  def completed_review(source: nil)
    select_focus([pick('BLOCK-002', 'agent_managed')])
    prepare_tests
    candidate = ready(explain: true, source: source || archive_source) do |source|
      mapping = explanation(source)
      @payload = aligned_payload(mapping)
      bytes = JSON.generate(@payload)
      mapping.merge('code_aligned' => artifacts.evidence("#{base}/implementation/1/code-aligned.json", bytes))
    end
    complete(report(candidate))
    ComprehensionWorkflow::CompletionReview.new(artifacts)
  end

  def complete(final)
    completion = final.slice('design', 'approval', 'requirements', 'test_plan', 'implementation').merge(
      'status' => 'complete', 'completed_at' => time, 'verification' => "#{base}/verification/1.json"
    )
    artifacts.write('completion.json', completion)
  end

  def with_feedback_session(discard_stdout: false, interrupt: false,
                            cli: File.expand_path('../bin/comprehension-artifacts', __dir__))
    Open3.popen3(RbConfig.ruby, cli, '--project', @project, '--slice', 'explanations',
                 'serve-completion-review', *design_args, chdir: @project) do |input, output, error, process|
      input.close
      begin
        address = Timeout.timeout(10) { error.gets }.to_s[%r{http://\S+}]
        expect(address).not_to be_nil
        yield URI(address)
        finish_feedback_session(process, output, discard_stdout:, interrupt:)
      ensure
        Process.kill('TERM', process.pid) if process.alive?
      end
    end
  end

  def finish_feedback_session(process, output, discard_stdout:, interrupt:)
    Process.kill('INT', process.pid) if interrupt
    expected_exit = interrupt ? 1 : 0
    expect(Timeout.timeout(10) { process.value }.exitstatus).to eq(expected_exit)
    JSON.parse(output.read) unless interrupt || discard_stdout
  end

  def post_feedback(uri, input, origin: nil)
    Net::HTTP.post(uri, JSON.generate(input),
                   'Content-Type' => 'application/json', 'Origin' => origin || "http://#{uri.host}:#{uri.port}")
  end

  it 'renders verified code and inline notes in the shared layout while keeping evidence in the artifacts' do
    review = completed_review
    File.write(File.join(@project, source_path), "WORKTREE CHANGE\n")
    html = review.html(*design_args)
    expect(html).to include('Annotated Implementation', 'Illustrative trace', 'Corresponding Approved Design',
                            'subject.rb:1–3', '<span class="k">def</span>', 'Teaching note for line 2')
    expect(html).to match(/id="BLOCK-001-code-0-L2".*?Return the literal value\..*?id="BLOCK-001-code-0-L3"/m)
    copy = html.match(%r{<textarea readonly[^>]*>\n(.*?)</textarea>}m)[1]
    expect(CGI.unescapeHTML(copy)).to eq("def subject\n  1\nend\n")
    expect(html).to include('class="code-reference"><a href="#BLOCK-', 'Read-only offline copy',
                            'class="review-outline"', 'href="#human-understanding"', 'Implementation Verified',
                            'Coverage not recorded')
    expect(html).not_to include('id="comprehension-review"')
    expect(html).to include('&lt;script&gt;literal teaching text&lt;/script&gt;')
    expect(html).not_to include('WORKTREE CHANGE', 'id="BLOCK-002"', '>Evidence<', 'CHECK-001', 'verification/1.json')
    expect(explanation_status).to eq('delivered')
    expect(target('BLOCK-001').fetch('coverage')).to include('recorded' => false, 'note' => 'Coverage not recorded')
  end

  it 'exports the saved walkthrough offline with exact snapshot bytes, design context and linked evidence' do
    completed_review
    saved = store.persisted_paths.to_h { |path| [path, store.read(path)] }
    pending = resume_completion
    File.write(File.join(@project, source_path), "WORKTREE CHANGE\n")
    path, markdown = export_walkthrough
    expect(path).to eq(store.path('completion-walkthrough.md'))
    expect(markdown).to include('[v1.0](versions/v1.0/draft.md)', @design.fetch('sha256'),
                                'File manifest with retained snapshot', 'snapshot.tar.gz',
                                '[Conformant](versions/v1.0/verification/1.json)')
    expect(markdown).to include('### BLOCK-001 · Check design reference', 'Return the selected design path.',
                                '` subject.rb:1–3 `', "```ruby\ndef subject\n  1\nend\n```",
                                '` subject.rb:2 ` · Return the literal value.',
                                "#### Illustrative trace\n\n1. Call subject.\n2. Returns 1.")
    expect(markdown).to include('### RATIONALE-003 · Validate the current reference',
                                'The recommendation can come from several related blocks.',
                                '](#target-block-001-excerpt-1)', 'Inspect observed result',
                                '[` versions/v1.0/verification/1.json `](versions/v1.0/verification/1.json)')
    expect(markdown).not_to include('WORKTREE CHANGE', '<script>', '<form', 'http://127.0.0.1')
    expect(export_walkthrough).to eq([path, markdown])
    expect(resume_completion).to eq(pending)
    expect(store.persisted_paths.sort).to eq((saved.keys + ['completion-walkthrough.md']).sort)
    saved.each { |artifact, bytes| expect(store.read(artifact)).to eq(bytes) }
  end

  it 'exports the pinned Git candidate with safe fencing and preserves a saved sign-off during refresh' do
    source_for(1)
    bytes = "def subject\n  1 # ```\nend"
    File.binwrite(File.join(@project, source_path), bytes)
    git('init', '-q')
    git('add', source_path)
    git('-c', 'user.name=Fixture', '-c', 'user.email=fixture@example.test',
        '-c', 'commit.gpgsign=false', 'commit', '-qm', 'Candidate')
    commit = git('rev-parse', 'HEAD').strip
    source = { 'kind' => 'git_commit', 'commit' => commit, 'scope' => [source_path] }
    completed_review(source:)
    save_completion_response('understood')
    signed_off = resume_completion
    expect(signed_off.dig('human_review', 'status')).to eq('signed_off')
    File.unlink(File.join(@project, source_path))

    cli = File.expand_path('../skills/comprehension-workflow/runtime/bin/comprehension-artifacts', __dir__)
    path, markdown = export_walkthrough(executable: cli)
    expect(markdown).to include("Git commit \x60 #{commit} \x60", "\x60\x60\x60\x60ruby\n#{bytes}\n\x60\x60\x60\x60")
    File.open(path, 'a') { |file| file.write('Stale render') }
    expect(export_walkthrough).to eq([path, markdown])
    expect(resume_completion).to eq(signed_off)
  end

  it 'rejects missing or mismatched completion data and protects files during export failures' do
    output, error, status = completion_cli('completion-markdown', *design_args)
    expect(status).not_to be_success
    expect([output, error]).to eq(['', "Completion is required to export a walkthrough\n"])
    expect(store.exist?('completion-walkthrough.md')).to be(false)
    completed_review
    output, error, status = completion_cli('completion-markdown', 'v1.0', '0' * 64)
    expect(status).not_to be_success
    expect([output, error]).to eq(['', "Review does not match the completed Design\n"])
    path = store.path('completion-walkthrough.md')
    File.write(path, "# My notes\n")
    _, error, status = completion_cli('completion-markdown', *design_args)
    expect(status).not_to be_success
    expect(error).to include('existing file is not a generated walkthrough for this slice')
    expect(File.read(path)).to eq("# My notes\n")
    File.unlink(path)
    _, original = export_walkthrough
    File.binwrite(File.join(@project, 'snapshot.tar.gz'), 'TAMPERED')
    output, error, status = completion_cli('completion-markdown', *design_args)
    expect(status).not_to be_success
    expect(output).to be_empty
    expect(error).to include("Integrity error: #{attempt_path}: source: snapshot is missing or its SHA-256 changed")
    expect(File.binread(path)).to eq(original.b)
  end

  it 'explains missing teaching material alongside historical findings and their verified repair' do
    select_focus([pick('BLOCK-002', 'agent_managed')])
    prepare_tests
    failed = ready
    report(failed, failed: true, explain: false)
    prior = "#{base}/verification/1.json"
    repaired = ready(2, prior:)
    final = report(repaired, number: 2, explain: false, prior:)
    seal_capture(final, number: 2)

    _, markdown = export_walkthrough
    expect(markdown).to include('0 of', '**Explanation gap:** This attempt has no code-aligned explanation.',
                                '#### Approved behavioral pseudocode', 'Return the selected design path.',
                                'F-001 ` · Implementation drift · Unexpected result · ` BR-001',
                                "F-001 \x60 · Resolved · [\x60 #{prior} \x60](#{prior})",
                                "Repair [\x60 #{attempt_path(2)} \x60](#{attempt_path(2)}) " \
                                '· Evidence ` CHECK-001 `')
    expect(markdown).not_to include('#### Verified source excerpts', '```ruby')
  end

  it 'presents gaps for incorrect attempt identity, source digest and unverifiable executed examples' do
    completed_review
    @payload.fetch('targets').first.fetch('source_ranges').first['sha256'] = '0' * 64
    changed = ComprehensionWorkflow::CompletionReview.new(artifacts, explanation: JSON.generate(@payload))
    expect(changed.html(*design_args)).to include('Source digest does not match')
    evidence = { 'record' => "#{base}/verification/1.json", 'id' => 'CHECK-001' }
    @payload.fetch('targets').first.fetch('example').merge!('kind' => 'executed', 'evidence' => evidence)
    @payload.fetch('targets').first.fetch('source_ranges').first['sha256'] =
      Digest::SHA256.file(File.join(@project, source_path)).hexdigest
    changed = ComprehensionWorkflow::CompletionReview.new(artifacts, explanation: JSON.generate(@payload))
    expect(changed.html(*design_args)).to include('Executed examples need a successful run')
    @payload['source_sha256'] = '0' * 64
    stale = ComprehensionWorkflow::CompletionReview.new(artifacts, explanation: JSON.generate(@payload))
    expect(stale.html(*design_args)).to include('Source Identity does not match')
    expect { stale.serve(*design_args) }.to raise_error(ComprehensionWorkflow::ArtifactError, /checked code-aligned/)
  end

  it 'accepts browser feedback once per response and leaves engineering records byte-for-byte intact' do
    review = completed_review
    expect(review.feedback(*design_args)).to include('status' => 'not_acknowledged')
    identity = review.feedback(*design_args).fetch('review')
    original = %W[completion.json #{base}/decision.json #{base}/verification/1.json].to_h do |path|
      [path, store.read(path)]
    end
    %w[understood explanation_needed potential_issue potential_issue].each_with_index do |response, index|
      payload = { 'schema_version' => 1, 'review' => identity, 'response' => response }
      payload['text'] = 'Please inspect the boundary.' unless response == 'understood'
      result = with_feedback_session do |uri|
        html = Net::HTTP.get(uri)
        expect(html).to include('I understand this implementation / Sign off', 'Clarification required',
                                'Not ready to sign off')
        expect(html).to include('href="#comprehension-review"', 'class="review-form"', 'class="review-decision-text"')
        expect(post_feedback(uri, payload, origin: 'https://other.invalid').code).to eq('403')
        stale = payload.merge('review' => identity.merge('explanation_sha256' => '0' * 64))
        expect(post_feedback(uri, stale).code).to eq('409')
        expect(post_feedback(uri, payload.merge('text' => '   ')).code).to eq('409') if payload.key?('text')
        expect(post_feedback(uri, payload).code).to eq('200')
      end
      number = [index + 1, 3].min
      expect(result).to include('action' => response, 'path' => "comprehension-acknowledgements/#{number}.json")
      expect(review.feedback(*design_args)).to include('status' => response)
    end
    original.each { |path, bytes| expect(store.read(path)).to eq(bytes) }
    expect(artifacts.status).to include('phase' => 'complete')
    detached = ComprehensionWorkflow::CompletionReview.new(artifacts, explanation: JSON.pretty_generate(@payload))
    expect(detached.feedback(*design_args)).to include('status' => 'not_acknowledged')
  end

  def completion_cli(*args, input: '', executable: File.expand_path('../bin/comprehension-artifacts', __dir__))
    arguments = ['--project', @project, '--slice', 'explanations', *args]
    Open3.capture3(RbConfig.ruby, executable, *arguments, stdin_data: input)
  end

  def export_walkthrough(**options)
    output, error, status = completion_cli('completion-markdown', *design_args, **options)
    expect(status).to be_success, error
    path = JSON.parse(output).fetch('path')
    [path, File.read(path, encoding: 'UTF-8')]
  end

  def resume_completion
    output, error, status = completion_cli('resume')
    expect(status).to be_success, error
    JSON.parse(output)
  end

  def save_completion_response(response, text: nil)
    identity = resume_completion.dig('human_review', 'review')
    with_feedback_session(discard_stdout: true) do |uri|
      payload = { 'schema_version' => 1, 'review' => identity, 'response' => response }
      payload['text'] = text if text
      result = post_feedback(uri, payload)
      expect(result.code).to eq('200')
      message = JSON.parse(result.body).fetch('message')
      expect(message).to include('Resume Comprehension Workflow')
    end
  end

  it 'resumes a pending completion after interrupt and recovers a sign-off after losing stdout' do
    completed_review
    pending = resume_completion
    expect(pending).to include('phase' => 'complete', 'action' => 'done',
                               'human_review' => include('status' => 'pending', 'next_action' => 'present'))
    with_feedback_session(interrupt: true) { |uri| expect(Net::HTTP.get(uri)).to include('id="comprehension-review"') }
    expect(resume_completion).to eq(pending)
    save_completion_response('understood')
    expect(resume_completion.fetch('human_review')).to include('status' => 'signed_off', 'next_action' => 'none')
    expect(artifacts.status).to eq(pending.except('human_review'))
    expect(result).to include('functional_conformance' => 'conformant')
  end

  it 'serves the Completion Review with all assets from the packaged controller' do
    completed_review
    cli = File.expand_path('../skills/comprehension-workflow/runtime/bin/comprehension-artifacts', __dir__)
    with_feedback_session(cli:, interrupt: true) do |uri|
      response = Net::HTTP.get_response(uri)
      expect(response.code).to eq('200')
      expect(response.body).to include('<style>', 'id="comprehension-review"', '<script>')
    end
  end

  it 'records a durable answer and presents the same review again without rewriting the question' do
    completed_review
    save_completion_response('explanation_needed', text: 'Why is that the return value?')
    pending = resume_completion.fetch('human_review')
    expect(pending).to include('status' => 'clarification_required', 'next_action' => 'answer')
    question = pending.dig('latest', 'path')
    original = store.read(question)
    answer = JSON.generate('answer' => 'The checked method returns the literal on line 2.')
    output, error, status = completion_cli('completion-answer', question, '-', input: answer)
    expect(status).to be_success, error
    saved = JSON.parse(output)
    expect(saved.dig('record', 'feedback')).to eq(question)
    expect(completion_cli('completion-answer', question, '-', input: answer).first).to eq(output)
    expect(completion_cli('completion-answer', question, '-', input: '{"answer":"Changed"}').last).not_to be_success
    expect(store.read(question)).to eq(original)
    expect(resume_completion.fetch('human_review')).to include('status' => 'pending', 'next_action' => 'present',
                                                               'review' => pending.fetch('review'), 'answer' => saved)
    save_completion_response('explanation_needed', text: 'Why is that the return value?')
    expect(resume_completion.dig('human_review', 'latest', 'path')).to end_with('/2.json')
    expect(resume_completion.dig('human_review', 'next_action')).to eq('answer')
  end

  it 'accepts not-ready feedback for a valid walkthrough with gaps and preserves functional completion' do
    start_capture
    source = source_for(1)
    candidate = artifacts.write(attempt_path, captured_candidate(source, result: 1), finalize_comprehension: true)
    seal_capture(report(candidate, explain: false))
    save_completion_response('potential_issue', text: 'I need evidence for the behaviour.')
    expect(resume_completion.fetch('human_review')).to include('status' => 'pending_with_feedback',
                                                               'next_action' => 'reconsider')
    expect(result).to include('functional_conformance' => 'conformant')
    expect(target('BLOCK-001')).to include('status' => 'missing')
    expect(artifacts.status).to include('phase' => 'complete', 'action' => 'done')
  end

  it 'preserves a historical completion with no saved walkthrough' do
    prepare_tests
    seal_capture(report(ready, explain: false))
    expect(resume_completion).to include('phase' => 'complete', 'action' => 'done',
                                         'human_review' => include('status' => 'unavailable', 'next_action' => 'none'))
    expect(store.numbered('comprehension-acknowledgements')).to be_empty
  end
  def capture
    ComprehensionWorkflow::ComprehensionCapture.new(artifacts)
  end

  def start_capture(extra_focus = {})
    selected = { 'BLOCK-001' => 'summary', 'BLOCK-002' => 'walkthrough' }.merge(extra_focus)
    goals = artifacts.focus_context(@input).to_h.fetch('targets')
    select_focus(goals.map do |goal|
      id = goal.fetch('target_id')
      pick(id, selected.fetch(id, 'agent_managed'), goal.fetch('target_type'))
    end)
    prepare_tests
    artifacts.write(attempt_path, approved.merge('requirements' => "#{base}/requirements/1.json",
                                                 'test_plan' => "#{base}/test-plans/1.json",
                                                 'started_at' => time, 'status' => 'in_progress'))
  end

  def authored_capture(id, level, path, overview, range: 1..3)
    entry = pick(id, level).merge(
      'source_ranges' => [{ 'path' => path, 'start_line' => range.begin, 'end_line' => range.end,
                            'sha256' => Digest::SHA256.file(File.join(@project, path)).hexdigest }],
      'overview' => overview, 'notes' => [{ 'path' => path, 'line' => range.end, 'text' => 'Read this line.' }]
    )
    if level == 'walkthrough'
      entry['example'] =
        { 'kind' => 'illustrative', 'steps' => ['Call the method.', 'Read the literal returned value.'] }
    end
    entry
  end

  def captured_candidate(source, result:)
    run = ComprehensionWorkflow::CommandCapture.new(store).run(
      "#{base}/implementation/1/run-001.log", 'RUN-001', '.',
      [RbConfig.ruby, '-r', './subject.rb', '-e', "abort unless subject == #{result}; puts '1 example, 0 failures'"],
      source: source
    )
    store.record(attempt_path).merge(
      'status' => 'ready_for_verification', 'recorded_at' => time, 'summary' => 'Ready candidate',
      'source' => source, 'changes' => [source_path], 'test_runs' => [run]
    )
  end

  def seal_capture(verification, number: 1)
    fields = verification.slice('design', 'approval', 'requirements', 'test_plan', 'implementation')
    artifacts.write('completion.json', fields.merge('status' => 'complete', 'completed_at' => time,
                                                    'verification' => "#{base}/verification/#{number}.json"))
  end

  it 'captures in sequence, restores entries on resume, reconciles edits and verifies the final captured walkthrough' do
    start_capture
    source_for(1)
    first = authored_capture('BLOCK-001', 'summary', source_path, 'Captured the first operation.')
    first_revision = capture.save(attempt_path, first)
    expect(capture.progress(attempt_path).fetch('targets').map { |row| row['status'] }).to eq(%w[current missing])

    agent = ComprehensionWorkflow::Artifacts.new(@project, 'explanations')
    resumed = agent.resume.dig('comprehension_progress', 'targets')
    expect(resumed.first).to include('capture' => first_revision.fetch('path'), 'entry' => first)
    expect(resumed.first).to have_key('design_text')

    second = authored_capture('BLOCK-002', 'walkthrough', source_path, 'Captured the second operation.', range: 2..2)
    second['source_ranges'] += first.fetch('source_ranges')
    second_revision = ComprehensionWorkflow::ComprehensionCapture.new(agent).save(attempt_path, second)
    expect(second_revision.fetch('path')).to end_with('/2.json')
    expect(capture.save(attempt_path, second)).to eq(second_revision)

    source = source_for(2)
    stale = capture.progress(attempt_path).fetch('targets')
    expect(stale).to all(include('status' => 'needs_reconciliation', 'gap' => /Source digest/))
    expect { capture.save(attempt_path, first) }.to raise_error(ComprehensionWorkflow::ArtifactError, /Source digest/)

    newer_first = authored_capture('BLOCK-001', 'summary', source_path, 'Rechecked first operation against new source.')
    newer_second = authored_capture('BLOCK-002', 'walkthrough', source_path, 'Walkthrough saved before finalization.')
    capture.save(attempt_path, newer_first)
    capture.save(attempt_path, newer_second)
    expect(capture.progress(attempt_path).fetch('targets')).to all(include('status' => 'current'))
    expect(store.record(first_revision.fetch('path')).fetch('entry')).to eq(first)

    candidate_input = captured_candidate(source, result: 2)
    candidate = artifacts.write(attempt_path, candidate_input)
    mapping = candidate.fetch('comprehension')
    expect(mapping.dig('capture', 'gaps')).to be_empty
    expect(artifacts.write(attempt_path, candidate_input)).to eq(candidate)
    expect do
      capture.save(attempt_path, newer_second)
    end.to raise_error(ComprehensionWorkflow::ArtifactError, /in-progress/)
    aligned = store.record(mapping.dig('code_aligned', 'path'))
    expect(aligned.fetch('targets').map { |entry| entry.fetch('overview') })
      .to eq([newer_first.fetch('overview'), newer_second.fetch('overview')])
    expect(explanation_status).not_to eq('delivered')

    seal_capture(report(candidate))
    expect(explanation_status).to eq('delivered')
    html = ComprehensionWorkflow::CompletionReview.new(artifacts).html(*design_args)
    expect(html).to include('Walkthrough saved before finalization.', 'Annotated Implementation')
  end

  it 'keeps stale and missing capture gaps separate from functional verification' do
    start_capture
    source_for(1)
    capture.save(attempt_path, authored_capture('BLOCK-001', 'summary', source_path, 'This statement is stale.'))
    source = source_for(2)
    candidate = artifacts.write(attempt_path, captured_candidate(source, result: 2))
    gaps = candidate.dig('comprehension', 'capture', 'gaps')
    expect(gaps.map { |entry| entry.fetch('status') }).to eq(%w[stale missing])
    seal_capture(report(candidate))
    expect(result).to include('functional_conformance' => 'conformant')
    expect(target('BLOCK-001')).to include('status' => 'stale', 'gap' => /Source digest/)
    expect(target('BLOCK-002')).to include('status' => 'missing', 'gap' => /No capture/)
    html = ComprehensionWorkflow::CompletionReview.new(artifacts).html(*design_args)
    expect(html).to include('Implementation Verified', 'No capture saved', 'Source digest does not match')
    expect(html).not_to include('This statement is stale.')
  end

  it 'uses CLI capture progress and withholds unchecked explanations from Completion Review' do
    start_capture
    source = source_for(1)
    arguments = ['--project', @project, '--slice', 'explanations']
    cli = File.expand_path('../bin/comprehension-artifacts', __dir__)
    raw, error, process = Open3.capture3(RbConfig.ruby, cli, *arguments, 'comprehension-progress', attempt_path)
    expect(process).to be_success, error
    expect(JSON.parse(raw).fetch('targets')).to all(include('status' => 'missing'))

    entry = authored_capture('BLOCK-001', 'summary', source_path, 'Unverified teaching text.')
    raw, error, process = Open3.capture3(RbConfig.ruby, cli, *arguments, 'capture-comprehension', attempt_path, '-',
                                         stdin_data: JSON.generate(entry))
    expect(process).to be_success, error
    expect(JSON.parse(raw).dig('record', 'entry')).to eq(entry)
    input = captured_candidate(source, result: 1)
    raw, error, process = Open3.capture3(RbConfig.ruby, cli, *arguments, 'finalize-comprehension', attempt_path, '-',
                                         stdin_data: JSON.generate(input))
    expect(process).to be_success, error
    candidate = JSON.parse(raw)
    expect(candidate.dig('comprehension', 'capture', 'gaps').first).to include('target_id' => 'BLOCK-002')
    seal_capture(report(candidate, explain: false))
    expect(target('BLOCK-001')).to include('status' => 'unverified')
    html = ComprehensionWorkflow::CompletionReview.new(artifacts).html(*design_args)
    expect(html).to include('Explanation not independently verified.', 'No capture saved')
    expect(html).not_to include('Unverified teaching text.')
  end

  it 'checks an explicit finalization with no captures and does not create engineering failures' do
    start_capture
    source = source_for(1)
    ready = captured_candidate(source, result: 1)
    candidate = artifacts.write(attempt_path, ready, finalize_comprehension: true)
    expect(candidate.dig('comprehension', 'capture', 'gaps')).to all(include('status' => 'missing'))
    expect(explanation_status).to eq('missing')
    expect(artifacts.status).to include('phase' => 'verification', 'action' => 'verify')
  end

  it 'keeps captures in unchanged files current when an unrelated mapped file changes' do
    start_capture
    source_for(1)
    second_path = File.join(@project, 'other.rb')
    File.write(second_path, "def other\n  1\nend\n")
    capture.save(attempt_path, authored_capture('BLOCK-001', 'summary', source_path, 'Read subject.'))
    capture.save(attempt_path, authored_capture('BLOCK-002', 'walkthrough', 'other.rb', 'Read other.'))
    File.write(second_path, "def other\n  2\nend\n")
    rows = capture.progress(attempt_path).fetch('targets')
    expect(rows.map { |row| row['status'] }).to eq(%w[current needs_reconciliation])
  end

  def discovery_input(id = 'IMPL-001', category: 'concurrency_reliability')
    { 'design' => @design, 'implementation' => attempt_path, 'candidates' => [{
      'id' => id, 'relation' => 'new_compatible', 'fact' => 'Serialize concurrent reviews.',
      'comparison' => 'The lock preserves the agreed review result.',
      'source' => { 'path' => source_path, 'line' => 3,
                    'sha256' => Digest::SHA256.file(File.join(@project, source_path)).hexdigest },
      'design_line' => 32, 'block_ids' => ['BLOCK-002'],
      'assessments' => [{ 'category' => category, 'reason' => 'Coordinate access to the existing result.' }]
    }] }
  end

  def discovery_capture(id, overview, level: 'walkthrough')
    entry = authored_capture(id, level, source_path, overview).merge('target_type' => 'implementation_discovery')
    entry.fetch('notes').first['text'] = 'The mutex serializes access to the review result.'
    entry
  end

  def discover(input = discovery_input)
    ComprehensionWorkflow::ImplementationDiscoveries.new(artifacts).register(input)
  end

  it 'registers an assessed discovery through the CLI and recovers it after the process exits' do
    start_capture
    source_for(1, locked: true)
    initial = discovery_input
    read_only_result = artifacts.implementation_escalations(initial)
    expect(read_only_result).not_to have_key('discovery')
    cli = File.expand_path('../bin/comprehension-artifacts', __dir__)
    raw, error, process = Open3.capture3(RbConfig.ruby, cli, '--project', @project, '--slice', 'explanations',
                                         'record-implementation-discovery', '-', stdin_data: JSON.generate(initial))
    expect(process).to be_success, error
    entry = JSON.parse(raw).fetch('discovery')
    record = entry.fetch('record')
    expect(record).to include('implementation' => attempt_path, 'design' => @design,
                              'policy_sha256' => @review.dig('policy_snapshot', 'sha256'),
                              'related' => %w[BLOCK-002 RATIONALE-003])
    expect(record.fetch('finding')).to include('id' => 'IMPL-001', 'level' => 'walkthrough')

    agent = ComprehensionWorkflow::Artifacts.new(@project, 'explanations')
    resumed = agent.resume.dig('comprehension_progress', 'targets').last
    expect(resumed).to include('target_id' => 'IMPL-001', 'status' => 'missing', 'discovery' => entry.fetch('path'))
    expect(discover(initial.to_a.reverse.to_h).fetch('discovery')).to eq(entry)
    amended = discovery_input
    amended.fetch('candidates').first['fact'] = 'Use a different mechanism.'
    expect { discover(amended) }.to raise_error(ComprehensionWorkflow::ArtifactError, /different registration/)
    expect(store.record(entry.fetch('path'))).to eq(record)
    expect(store.numbered(File.dirname(entry.fetch('path'))).size).to eq(1)
  end

  it 'registers only significant compatible findings under the frozen policy' do
    start_capture
    source_for(1, locked: true)
    policy = File.join(@project, '.comprehension-workflow', 'comprehension-policy.yml')
    File.write(policy, "version: 1\ncategories: {concurrency_reliability: {level: agent_managed}}\n")
    ordinary = discover(discovery_input(category: 'defensive_programming'))
    expect(ordinary.fetch('candidates').first).to include('status' => 'unchanged', 'level' => 'agent_managed')
    expect(ordinary).not_to have_key('discovery')
    { 'already_designed' => 'continue', 'needs_context' => 'needs_context',
      'design_conflict' => 'design_defect_required' }.each do |relation, action|
      input = discovery_input
      input['candidates'] = input.fetch('candidates').map do |row|
        row.except('assessments').merge('relation' => relation)
      end
      result = discover(input)
      expect(result).to include('action' => action)
      expect(result).not_to have_key('discovery')
    end
    targets = capture.progress(attempt_path).fetch('targets')
    expect(targets.map { |row| row['target_id'] }).to eq(%w[BLOCK-001 BLOCK-002])
    expect(discover.dig('discovery', 'record', 'finding', 'level')).to eq('walkthrough')
    expect(artifacts.status).to include('phase' => 'implementation', 'action' => 'resume_attempt')

    defect = discovery_input
    conflict = defect.fetch('candidates').first.except('assessments').merge('relation' => 'design_conflict')
    defect['candidates'] = [conflict]
    expect(discover(defect)).to include('action' => 'design_defect_required')
    defect_record = approved.merge('phase' => 'implementation', 'design_location' => 'Purpose',
                                   'reason' => 'Caller behavior must change.', 'recorded_at' => time,
                                   'impact' => 'Existing clients would receive a different result.',
                                   'evidence' => [attempt_path])
    artifacts.write("#{base}/design-defect.json", defect_record)
    expect(artifacts.status).to include('phase' => 'design', 'action' => 'revise')
  end

  it 'reconciles changed source and shows independently verified discoveries alongside Design targets' do
    start_capture
    source_for(1, locked: true)
    initial = discovery_input
    registered = discover(initial).fetch('discovery')
    capture.save(attempt_path, discovery_capture('IMPL-001', 'Earlier explanation.'))
    source = source_for(2, locked: true)
    expect(discover(initial).fetch('discovery')).to eq(registered)
    expect(capture.progress(attempt_path).fetch('targets').last)
      .to include('target_id' => 'IMPL-001', 'status' => 'needs_reconciliation', 'gap' => /Source digest/)

    capture.save(attempt_path, discovery_capture('IMPL-001', 'Explain the final decision.'))
    capture.save(attempt_path, authored_capture('BLOCK-002', 'walkthrough', source_path, 'Explain the Design block.'))
    candidate = artifacts.write(attempt_path, captured_candidate(source, result: 2))
    expect { discover }.to raise_error(ComprehensionWorkflow::ArtifactError, /current in-progress attempt/)
    expect(target('IMPL-001')).to include('status' => 'unverified')
    seal_capture(report(candidate))
    expect(result).to include('functional_conformance' => 'conformant')
    expect(target('IMPL-001')).to include('status' => 'delivered', 'evidence_ids' => ['CHECK-001'])
    html = ComprehensionWorkflow::CompletionReview.new(artifacts).html(*design_args)
    expect(html).to include('Implementation Discovery · Walkthrough', 'Explain the final decision.',
                            'The lock preserves the agreed review result.', 'href="#IMPL-001"', 'href="#BLOCK-002"')
    expect(html).to include('REVIEW_LOCK', 'The mutex serializes access to the review result.')
    expect(html).not_to include('Earlier explanation.')
    _, markdown = export_walkthrough
    discovery = markdown.split('## Implementation Discoveries').last
    expect(discovery).to include('### IMPL-001', '**Detail level:** Walkthrough', 'Explain the final decision.',
                                 'The lock preserves the agreed review result.', '](#target-block-002)',
                                 'The mutex serializes access to the review result.')
    expect(discovery).not_to include('Earlier explanation.')

    path = registered.fetch('path')
    tampered = store.record(path)
    tampered.fetch('finding')['comparison'] = 'A changed discovery record.'
    File.write(store.path(path), JSON.generate(tampered))
    expect(result).to include('functional_conformance' => 'conformant')
    expect(target('IMPL-001')).to include('status' => 'stale', 'gap' => /discovery records/)
  end

  it 'finalizes registered discoveries without captures on the ordinary ready write' do
    start_capture
    source = source_for(1, locked: true)
    discover
    candidate = artifacts.write(attempt_path, captured_candidate(source, result: 1))
    expect(candidate.dig('comprehension', 'capture', 'gaps'))
      .to include(include('target_id' => 'IMPL-001', 'status' => 'missing'))
    seal_capture(report(candidate, explain: false))
    expect(result).to include('functional_conformance' => 'conformant')
    expect(target('IMPL-001')).to include('status' => 'missing')
  end

  it 'reports missing, stale and independently unchecked discoveries as separate comprehension gaps' do
    start_capture
    source_for(1, locked: true)
    discover
    capture.save(attempt_path, discovery_capture('IMPL-001', 'Stale discovery teaching text.'))
    source = source_for(2, locked: true)
    discover(discovery_input('IMPL-002'))
    discover(discovery_input('IMPL-003', category: 'error_recovery'))
    capture.save(attempt_path, discovery_capture('IMPL-003', 'Unchecked discovery teaching text.', level: 'summary'))
    candidate = artifacts.write(attempt_path, captured_candidate(source, result: 2))
    seal_capture(report(candidate, explain: false))
    expect(result).to include('functional_conformance' => 'conformant')
    expect(%w[IMPL-001 IMPL-002 IMPL-003].map { |id| target(id)['status'] }).to eq(%w[stale missing unverified])
    html = ComprehensionWorkflow::CompletionReview.new(artifacts).html(*design_args)
    expect(html).to include('Implementation Verified', 'Source digest', 'No capture saved',
                            'No matching independent explanation check')
    expect(html).not_to include('Stale discovery teaching text.', 'Unchecked discovery teaching text.')
    _, markdown = export_walkthrough
    expect(markdown).to include('**Explanation gap (Stale):**', '**Explanation gap (Missing):** No capture saved',
                                '**Explanation gap:** Explanation not independently verified.')
    expect(markdown).not_to include('Stale discovery teaching text.', 'Unchecked discovery teaching text.')

    review = ComprehensionWorkflow::CompletionReview.new(artifacts).feedback(*design_args).fetch('review')
    with_feedback_session do |uri|
      page = Net::HTTP.get(uri)
      expect(page).to include('Implementation Discoveries', 'No capture saved', 'id="comprehension-review"')
      response = { 'schema_version' => 1, 'review' => review, 'response' => 'explanation_needed',
                   'text' => 'Please explain the missing discovery.' }
      expect(post_feedback(uri, response).code).to eq('200')
    end
    expect(result).to include('functional_conformance' => 'conformant')
  end

  it 'requires matching explanation bytes and positive independent evidence before delivery' do
    start_capture
    source = source_for(1, locked: true)
    discover
    capture.save(attempt_path, discovery_capture('IMPL-001', 'Review the registered decision.'))
    candidate = artifacts.write(attempt_path, captured_candidate(source, result: 1))
    rejected = report(candidate) { |record| record['comprehension_review']['code_aligned_sha256'] = '0' * 64 }
    expect(target('IMPL-001')).to include('status' => 'unverified')
    unchecked = Marshal.load(Marshal.dump(rejected))
    review = unchecked.fetch('comprehension_review')
    review['code_aligned_sha256'] = candidate.dig('comprehension', 'code_aligned', 'sha256')
    review.fetch('targets').first['evidence_ids'] = []
    artifacts.write("#{base}/verification/2.json", unchecked)
    expect(target('IMPL-001')).to include('status' => 'unverified', 'gap' => /verification evidence/)
  end

  def test_case
    { 'path' => 'evidence_test.rb', 'name' => 'rejects a stale evidence reference' }
  end

  def coverage_candidate
    start_capture('RATIONALE-003' => 'summary')
    source_for(1, locked: true)
    path = File.join(@project, source_path)
    File.open(path, 'a') { |file| file.write("def check_evidence(reference)\n  reference == :current\nend\n") }
    receipt = "CW_TEST_CASE #{JSON.generate(test_case.merge('result' => 'passed'))}"
    File.write(File.join(@project, test_case.fetch('path')), <<~RUBY)
      require_relative 'subject'
      abort 'expected stale evidence to be rejected' unless check_evidence(:stale) == false
      puts #{receipt.inspect} unless ARGV.any?
      puts '1 example, 0 failures'
    RUBY
    source = coverage_snapshot([source_path, test_case.fetch('path')])
    discover
    capture.save(attempt_path,
                 authored_capture('BLOCK-002', 'walkthrough', source_path, 'Checks the current reference.'))
    artifacts.write(attempt_path, captured_candidate(source, result: 1))
  end

  def coverage_snapshot(paths)
    snapshot = File.join(@project, 'coverage.tar')
    files = paths.map do |relative|
      { 'path' => relative, 'sha256' => Digest::SHA256.file(File.join(@project, relative)).hexdigest }
    end
    File.open(snapshot, 'wb') do |output|
      Gem::Package::TarWriter.new(output) do |archive|
        paths.each do |relative|
          bytes = File.binread(File.join(@project, relative))
          archive.add_file_simple(relative, 0o644, bytes.bytesize) { |entry| entry.write(bytes) }
        end
      end
    end
    { 'kind' => 'file_manifest', 'scope' => paths, 'files' => files,
      'snapshot' => { 'path' => 'coverage.tar', 'sha256' => Digest::SHA256.file(snapshot).hexdigest,
                      'restore' => 'tar xf coverage.tar' } }
  end

  def independent_case_run(*args, number: 1)
    ComprehensionWorkflow::CommandCapture.new(store).run(
      "#{base}/verification/#{number}/behavior.log", 'RUN-BEHAVIOR', '.',
      [RbConfig.ruby, test_case.fetch('path'), *args]
    )
  end

  def direct_coverage
    pick('BLOCK-002', 'walkthrough').except('level').merge(
      'status' => 'directly_tested', 'evidence_id' => 'RUN-BEHAVIOR', 'test_case' => test_case,
      'note' => 'Asserts false for a stale reference, exercising the evidence validation boundary.'
    )
  end

  def other_coverage
    { 'target_type' => 'implementation_discovery', 'target_id' => 'IMPL-001',
      'status' => 'verified_another_way', 'evidence_id' => 'CHECK-001',
      'note' => 'Inspected how the mutex guards the review result.' }
  end

  def annotate_coverage(record, rows, run = nil)
    record['target_coverage'] = { 'schema_version' => 1, 'targets' => rows }
    record['test_runs'] = [run] if run
  end

  it 'shows named test and source-inspection coverage alongside explanations and explanation gaps' do
    candidate = coverage_candidate
    run = independent_case_run
    verified = report(candidate) do |record|
      record.fetch('checks').first['source_location']['line'] = 3
      annotate_coverage(record, [direct_coverage, other_coverage], run)
    end
    seal_capture(verified)
    expect(result).to include('functional_conformance' => 'conformant')
    expect(target('BLOCK-002')).to include('status' => 'delivered')
    expect(target('BLOCK-002').fetch('coverage')).to include('status' => 'directly_tested',
                                                             'evidence' => include('test_case' => test_case))
    expect(target('IMPL-001')).to include('status' => 'missing',
                                          'coverage' => include('status' => 'verified_another_way'))
    expect(target('BLOCK-001').fetch('coverage')).to include('status' => 'uncovered', 'recorded' => true)
    expect(target('RATIONALE-003').fetch('coverage')).to include('status' => 'uncovered')
    html = ComprehensionWorkflow::CompletionReview.new(artifacts).html(*design_args)
    expect(html).to include('Coverage · Directly tested', 'Coverage · Verified another way', 'Coverage · Uncovered',
                            test_case.fetch('name'), 'RUN-BEHAVIOR', 'subject.rb:3', 'No capture saved')
    expect(html).not_to include(run.fetch('command'))
    _, markdown = export_walkthrough
    expect(markdown).to include('**Coverage · Directly tested:** Asserts false for a stale reference',
                                'rejects a stale evidence reference (` evidence_test.rb `)', 'RUN-BEHAVIOR',
                                '**Coverage · Verified another way:** Inspected how the mutex guards the review result',
                                'subject.rb:3', '**Coverage · Uncovered:** No target-specific verification evidence',
                                '**Explanation gap (Missing):** No capture saved')
    File.write(File.join(@project, source_path), "def subject; 2; end\n")
    expect(target('BLOCK-002').dig('coverage', 'status')).to eq('directly_tested')
  end

  it 'rejects suite-only results and incorrect target or case associations before publishing' do
    candidate = coverage_candidate
    aggregate = independent_case_run('--aggregate-only')
    expect do
      report(candidate) { |record| annotate_coverage(record, [direct_coverage], aggregate) }
    end.to raise_error(ComprehensionWorkflow::ArtifactError, /exact test case passed/)
    record = report(candidate) { |value| annotate_coverage(value, [], aggregate) }
    expect(record.fetch('result')).to eq('conformant')
    expect(candidate.dig('comprehension', 'targets').first.fetch('test_run_ids')).to include('RUN-001')
    expect(target('BLOCK-002').dig('coverage', 'status')).to eq('uncovered')
  end

  it 'rejects unknown targets, wrong names, and evidence copied from a different report' do
    candidate = coverage_candidate
    run = independent_case_run
    wrong = direct_coverage.merge('test_case' => test_case.merge('name' => 'calls validation without an assertion'))
    unknown = other_coverage.merge('target_id' => 'IMPL-999')
    wrong_kind = other_coverage.merge('evidence_id' => run.fetch('id'))
    unreasoned = direct_coverage.merge('note' => ' ')
    bad_claims = [[wrong, /exact test case passed/], [unknown, /unknown coverage target/],
                  [wrong_kind, /passing check in this verification report/], [unreasoned, /note: expected nonempty/]]
    bad_claims.each do |row, error|
      expect do
        report(candidate) { |record| annotate_coverage(record, [row], run) }
      end.to raise_error(ComprehensionWorkflow::ArtifactError, error)
    end
    first = report(candidate) { |record| annotate_coverage(record, [direct_coverage], run) }
    expect do
      artifacts.write("#{base}/verification/2.json", first)
    end.to raise_error(ComprehensionWorkflow::ArtifactError, /another attempt/)
    expect(store.numbered("#{base}/verification").size).to eq(1)
  end

  it 'rejects stale and cross-attempt evidence while an active candidate is being verified' do
    candidate = coverage_candidate
    run = independent_case_run
    expect do
      report(candidate) do |record|
        annotate_coverage(record, [direct_coverage], run.merge('implementation' => attempt_path(2)))
      end
    end.to raise_error(ComprehensionWorkflow::ArtifactError, /captured metadata|candidate mismatch/)
    File.write(File.join(@project, source_path), "def subject; 2; end\n")
    expect do
      report(candidate) { |record| annotate_coverage(record, [direct_coverage], run) }
    end.to raise_error(ComprehensionWorkflow::ArtifactError, /current implementation|next step|workspace/)
    expect(store.numbered("#{base}/verification")).to be_empty
  end
end
