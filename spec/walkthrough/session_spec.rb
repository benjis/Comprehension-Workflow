# frozen_string_literal: true

require 'fileutils'
require 'json'
require 'open3'
require 'shellwords'
require 'tmpdir'
require_relative '../../skills/cw/runtime/lib/comprehension_workflow/walkthrough/error'
require_relative '../../skills/cw/runtime/lib/comprehension_workflow/walkthrough/trace_reader'
require_relative '../../skills/cw/runtime/lib/comprehension_workflow/walkthrough/session'

RSpec.describe ComprehensionWorkflow::Walkthrough::Session do
  around do |example|
    Dir.mktmpdir('cw-walkthrough-session-') do |dir|
      @dir = File.realpath(dir)
      example.run
    end
  end

  def git(repo, *args)
    stdout, stderr, status = Open3.capture3('git', '-C', repo, *args)
    raise "git #{args.join(' ')} failed: #{stderr}" unless status.success?

    stdout.chomp
  end

  def init_repo
    repo = File.join(@dir, 'repo')
    FileUtils.mkdir_p(repo)
    git(repo, 'init')
    git(repo, 'config', 'user.email', 'session-test@example.com')
    git(repo, 'config', 'user.name', 'Session Test')
    File.write(File.join(repo, 'app.rb'), "puts 'hello'\n")
    git(repo, 'add', 'app.rb')
    git(repo, 'commit', '-m', 'init')
    repo
  end

  it 'locks baseline_sha and trace_path on begin and cleans up on capture' do
    repo = init_repo
    session = described_class.new(repo)

    started = session.begin
    trace_path = started.fetch('trace_path')
    expect(started.fetch('baseline_sha')).to eq(git(repo, 'rev-parse', 'HEAD'))
    expect(trace_path).to match(%r{\A/tmp/cw-trace-[0-9a-f]{16}\.jsonl\z})

    File.write(File.join(repo, 'app.rb'), "puts 'instrumented'\n")
    script = "File.write(#{trace_path.inspect}, { file: 'app.rb', line: 1, label: 'hi', data: { n: 1 } }.to_json)"
    cmd = "ruby -rjson -e #{Shellwords.escape(script)}"
    captured = session.capture(cmd: cmd)

    expect(captured).to eq(
      'status' => 'ok',
      'exit_code' => 0,
      'truncated' => false,
      'truncation_reason' => nil,
      'skipped_lines' => 0,
      'events' => [{ 'file' => 'app.rb', 'line' => 1, 'label' => 'hi', 'data' => { 'n' => 1 } }]
    )
    expect(File.read(File.join(repo, 'app.rb'))).to eq("puts 'hello'\n")
    expect(File.exist?(trace_path)).to be(false)
  ensure
    FileUtils.rm_f(trace_path) if trace_path
  end

  it 'executes ensure rollback and cleanup even if trace_reader raises an unexpected error' do
    repo = init_repo
    failing_reader = instance_double(ComprehensionWorkflow::Walkthrough::TraceReader)
    allow(failing_reader).to receive(:read).and_raise(RuntimeError, 'boom')

    session = described_class.new(repo, trace_reader: failing_reader)
    started = session.begin
    trace_path = started.fetch('trace_path')
    File.write(trace_path, "anything\n")
    File.write(File.join(repo, 'app.rb'), "puts 'dirty'\n")

    expect { session.capture(cmd: 'true') }.to raise_error(RuntimeError, 'boom')
    expect(File.read(File.join(repo, 'app.rb'))).to eq("puts 'hello'\n")
    expect(File.exist?(trace_path)).to be(false)
    expect(git(repo, 'status', '--porcelain')).to be_empty
  ensure
    FileUtils.rm_f(trace_path) if trace_path
  end

  it 'raises stale_lock_present with baseline_sha=nil when existing lock JSON is corrupted' do
    repo = init_repo
    session = described_class.new(repo)
    lock_path = File.expand_path(git(repo, 'rev-parse', '--git-path', 'cw-walkthrough-lock.json'), repo)
    File.write(lock_path, '{broken-json')

    expect { session.begin }.to raise_error(ComprehensionWorkflow::Walkthrough::Error) do |err|
      expect(err.code).to eq('stale_lock_present')
      expect(err.to_h).to include('error' => 'stale_lock_present', 'baseline_sha' => nil)
    end
    expect(File.read(lock_path)).to eq('{broken-json')
  end

  it 'raises git_error after reset when working tree remains dirty and still removes lock and trace' do
    repo = init_repo
    session = described_class.new(repo)
    started = session.begin
    trace_path = started.fetch('trace_path')
    lock_path = File.expand_path(git(repo, 'rev-parse', '--git-path', 'cw-walkthrough-lock.json'), repo)
    File.write(trace_path, "anything\n")
    File.write(File.join(repo, 'leftover.txt'), 'untracked')

    expect { session.capture(cmd: 'true') }.to raise_error(ComprehensionWorkflow::Walkthrough::Error) do |err|
      expect(err.code).to eq('git_error')
      expect(err.message).to include('Working tree is still dirty after reset', 'leftover.txt')
    end
    expect(File.exist?(trace_path)).to be(false)
    expect(File.exist?(lock_path)).to be(false)
  ensure
    FileUtils.rm_f(trace_path) if trace_path
  end
end
