# frozen_string_literal: true

require 'fileutils'
require 'open3'
require 'tmpdir'
require_relative '../../skills/cw/runtime/lib/comprehension_workflow/artifacts'
require_relative '../../skills/cw/runtime/lib/comprehension_workflow/implementation/commit_gate'

RSpec.describe ComprehensionWorkflow::Implementation::CommitGate do
  around do |example|
    Dir.mktmpdir('cw-commit-gate-spec') do |directory|
      @repo = File.join(File.realpath(directory), 'repo')
      Dir.mkdir(@repo)
      example.run
    end
  end

  let(:artifacts) { ComprehensionWorkflow::Artifacts.new(@repo, 'example') }
  let(:gate) { described_class.new(artifacts) }
  let(:error) { ComprehensionWorkflow::ArtifactError }
  let(:time) { '2026-12-11T00:00:00Z' }

  def git(*args)
    out, st = Open3.capture2e('git', '-C', @repo, *args)
    raise out unless st.success?

    out.strip
  end

  def init_repo
    git('init', '-qb', 'feat/implementation/example')
    git('config', 'user.name', 'CW Test')
    git('config', 'user.email', 'cw@example.test')
    git('config', 'commit.gpgsign', 'false')
    git('config', 'core.hooksPath', File::NULL)
    File.write(File.join(@repo, 'README.md'), "# Example\n")
    git('add', 'README.md')
    git('commit', '-qm', 'Baseline')
  end

  def setup_slice
    init_repo
    artifacts.create('slice_id' => 'example', 'title' => 'Example', 'goal' => 'Greet',
                     'scope' => 'lib/ and spec/', 'created_at' => time)
    design = artifacts.draft("# Example\n\n## Goal & Scope\n\nGreet user.\n")
                      .slice('slice_id', 'version', 'path', 'sha256')
    artifacts.approve
    common = { 'design' => design, 'approval' => 'versions/v1/decision.json' }
    write_preparation(common)
    common
  end

  def write_preparation(common)
    artifacts.write('versions/v1/requirements/1.json', common.merge(
                                                         'recorded_at' => time,
                                                         'requirements' => [{ 'id' => 'BR-001',
                                                                              'description' => 'Greet',
                                                                              'design_location' => 'Goal & Scope' }]
                                                       ))
    FileUtils.mkdir_p([File.join(@repo, 'lib'), File.join(@repo, 'spec')])
    File.write(File.join(@repo, 'lib/greeter.rb'), "def greet = 'hello'\n")
    File.write(File.join(@repo, 'spec/greeter_spec.rb'),
               "require_relative '../lib/greeter'\nraise unless greet == 'hello'\nputs '1 example, 0 failures'\n")
    artifacts.write('versions/v1/test-plans/1.json', common.merge(
                                                       'requirements' => 'versions/v1/requirements/1.json',
                                                       'intents_recorded_at' => time, 'prepared_at' => time,
                                                       'cases' => [{ 'id' => 'AT-001', 'requirement_ids' => ['BR-001'],
                                                                     'intent' => 'Greets', 'gap' => nil,
                                                                     'tests' => [{ 'path' => 'spec/greeter_spec.rb',
                                                                                   'case' => 'Greets' }] }]
                                                     ))
  end

  it 'runs tests, commits selected paths, and persists source-bound test_runs in one step' do
    common = setup_slice
    result = gate.run('paths' => ['lib/greeter.rb', 'spec/greeter_spec.rb'],
                      'scope' => ['lib/', 'spec/'],
                      'message' => 'Implement greeter',
                      'test_commands' => [[RbConfig.ruby, 'spec/greeter_spec.rb']])

    expect(result.dig('source', 'kind')).to eq('git_commit')
    expect(result.fetch('test_runs').size).to eq(1)
    run = result.fetch('test_runs').first
    expect(run).to include('id' => 'RUN-001', 'exit_code' => 0, 'passed' => 1, 'failed' => 0, 'skipped' => 0,
                           'output' => 'versions/v1/implementation/1/run-001.log',
                           'implementation' => 'versions/v1/implementation/1.json',
                           'source' => result.fetch('source'))
    expect(artifacts.store.read('versions/v1/implementation/1/run-001.log')).to include('1 example, 0 failures')

    artifacts.write('versions/v1/implementation/1.json', common.merge(
                                                           'requirements' => 'versions/v1/requirements/1.json',
                                                           'test_plan' => 'versions/v1/test-plans/1.json',
                                                           'status' => 'ready_for_verification',
                                                           'recorded_at' => time,
                                                           'summary' => 'Implemented greet with TDD.',
                                                           'changes' => ['lib/greeter.rb', 'spec/greeter_spec.rb'],
                                                           'test_runs' => result.fetch('test_runs'),
                                                           'source' => result.fetch('source')
                                                         ))
    expect(artifacts.status).to include('phase' => 'verification', 'action' => 'verify')
  end

  it 'leaves no orphaned logs when a test command or commit fails' do
    setup_slice
    expect do
      gate.run('paths' => ['lib/greeter.rb', 'spec/greeter_spec.rb'],
               'scope' => ['lib/', 'spec/'],
               'message' => 'Failing test',
               'test_commands' => [[RbConfig.ruby, '-e', 'exit 1']])
    end.to raise_error(error, /Required test command failed/)
    expect(artifacts.store.persisted_paths.grep(/run-/)).to be_empty
  end
end
