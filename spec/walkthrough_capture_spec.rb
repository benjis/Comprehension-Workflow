# frozen_string_literal: true

require 'fileutils'
require 'json'
require 'open3'
require 'rbconfig'
require 'shellwords'
require 'tmpdir'

RSpec.describe 'Walkthrough Two-Phase Capture CLI' do
  let(:cli) { File.expand_path('../bin/comprehension-artifacts', __dir__) }

  around do |example|
    @created_traces = []
    Dir.mktmpdir('cw-walkthrough-capture-') do |workspace|
      @workspace = File.realpath(workspace)
      example.run
    end
  ensure
    Array(@created_traces).each { |path| FileUtils.rm_f(path) }
  end

  def run_cli(project, *args)
    invoke = proc do
      Open3.capture3(RbConfig.ruby, cli, '--project', project, *args, chdir: @workspace)
    end
    return Bundler.with_unbundled_env(&invoke) if defined?(Bundler)

    invoke.call
  end

  def git(dir, *args)
    stdout, stderr, status = Open3.capture3('git', '-C', dir, *args)
    raise "git #{args.join(' ')} failed: #{stderr}" unless status.success?

    stdout.chomp
  end

  def create_clean_repo(name = 'repo')
    dir = File.join(@workspace, name)
    FileUtils.mkdir_p(dir)
    git(dir, 'init')
    git(dir, 'config', 'user.email', 'cw-test@example.com')
    git(dir, 'config', 'user.name', 'CW Test')
    File.write(File.join(dir, 'calculator.rb'), "def add(a, b)\n  a + b\nend\n")
    git(dir, 'add', 'calculator.rb')
    git(dir, 'commit', '-m', 'Initial commit')
    dir
  end

  def lock_file_path(repo)
    relative_git_path = git(repo, 'rev-parse', '--git-path', 'cw-walkthrough-lock.json')
    File.expand_path(relative_git_path, repo)
  end

  it 'routes walkthrough begin without --slice on a clean repo and writes lock state' do
    repo = create_clean_repo
    head_sha = git(repo, 'rev-parse', 'HEAD')

    stdout, stderr, status = run_cli(repo, 'walkthrough', 'begin')

    expect(status.exitstatus).to eq(0), stderr
    expect(stderr).to be_empty
    payload = JSON.parse(stdout)
    @created_traces << payload['trace_path']

    expect(payload['baseline_sha']).to eq(head_sha)
    expect(payload['trace_path']).to match(%r{\A/tmp/cw-trace-[0-9a-f]{16}\.jsonl\z})

    lock_path = lock_file_path(repo)
    expect(File.file?(lock_path)).to be(true)
    expect(JSON.parse(File.read(lock_path))).to eq(payload)
    expect(git(repo, 'status', '--porcelain')).to be_empty
  end

  it 'exits 1 with not_git_repo JSON on stdout for a non-Git directory without creating files' do
    non_repo = File.join(@workspace, 'plain-dir')
    FileUtils.mkdir_p(non_repo)
    before_traces = Dir.glob('/tmp/cw-trace-*.jsonl')

    stdout, stderr, status = run_cli(non_repo, 'walkthrough', 'begin')

    expect(status.exitstatus).to eq(1)
    expect(stderr).to be_empty
    payload = JSON.parse(stdout)
    expect(payload['error']).to eq('not_git_repo')
    expect(payload['message']).to be_a(String).and(satisfy { |msg| !msg.empty? })
    expect(Dir.children(non_repo)).to be_empty
    expect(Dir.glob('/tmp/cw-trace-*.jsonl')).to eq(before_traces)
  end

  it 'exits 1 with dirty_working_tree JSON for modified or untracked files without creating lock or trace' do
    repo = create_clean_repo
    File.write(File.join(repo, 'calculator.rb'), "# modified\n")
    before_traces = Dir.glob('/tmp/cw-trace-*.jsonl')

    stdout, stderr, status = run_cli(repo, 'walkthrough', 'begin')

    expect(status.exitstatus).to eq(1)
    expect(stderr).to be_empty
    payload = JSON.parse(stdout)
    expect(payload['error']).to eq('dirty_working_tree')
    expect(File.exist?(lock_file_path(repo))).to be(false)
    expect(Dir.glob('/tmp/cw-trace-*.jsonl')).to eq(before_traces)

    git(repo, 'checkout', '--', 'calculator.rb')
    FileUtils.mkdir_p(File.join(repo, '.comprehension-workflow'))
    File.write(File.join(repo, '.comprehension-workflow', 'note.txt'), 'untracked')

    untracked_stdout, untracked_stderr, untracked_status = run_cli(repo, 'walkthrough', 'begin')

    expect(untracked_status.exitstatus).to eq(1)
    expect(untracked_stderr).to be_empty
    expect(JSON.parse(untracked_stdout)['error']).to eq('dirty_working_tree')
    expect(File.exist?(lock_file_path(repo))).to be(false)
  end

  it 'exits 1 with structured error JSON for an unborn Git repository without commits' do
    empty_repo = File.join(@workspace, 'empty-repo')
    FileUtils.mkdir_p(empty_repo)
    git(empty_repo, 'init')
    before_traces = Dir.glob('/tmp/cw-trace-*.jsonl')

    stdout, stderr, status = run_cli(empty_repo, 'walkthrough', 'begin')

    expect(status.exitstatus).to eq(1)
    expect(stderr).to be_empty
    payload = JSON.parse(stdout)
    expect(payload['error']).to be_a(String).and(satisfy { |code| !code.empty? })
    expect(payload['message']).to be_a(String).and(satisfy { |msg| !msg.empty? })
    expect(File.exist?(lock_file_path(empty_repo))).to be(false)
    expect(Dir.glob('/tmp/cw-trace-*.jsonl')).to eq(before_traces)
  end

  it 'exits 1 with missing_lock or invalid_arguments without altering repo or deleting existing lock' do
    repo = create_clean_repo
    File.write(File.join(repo, 'calculator.rb'), "# edited before missing lock\n")

    missing_out, missing_err, missing_status = run_cli(repo, 'walkthrough', 'capture', '--cmd', 'true')
    expect(missing_status.exitstatus).to eq(1)
    expect(missing_err).to be_empty
    expect(JSON.parse(missing_out)['error']).to eq('missing_lock')
    expect(File.read(File.join(repo, 'calculator.rb'))).to eq("# edited before missing lock\n")

    git(repo, 'checkout', '--', 'calculator.rb')
    begin_out, _, begin_status = run_cli(repo, 'walkthrough', 'begin')
    expect(begin_status.exitstatus).to eq(0)
    @created_traces << JSON.parse(begin_out)['trace_path']

    File.write(File.join(repo, 'calculator.rb'), "# instrumented\n")

    no_cmd_out, no_cmd_err, no_cmd_status = run_cli(repo, 'walkthrough', 'capture')
    expect(no_cmd_status.exitstatus).to eq(1)
    expect(no_cmd_err).to be_empty
    expect(JSON.parse(no_cmd_out)['error']).to eq('invalid_arguments')

    empty_cmd_out, _, empty_cmd_status = run_cli(repo, 'walkthrough', 'capture', '--cmd', '   ')
    expect(empty_cmd_status.exitstatus).to eq(1)
    expect(JSON.parse(empty_cmd_out)['error']).to eq('invalid_arguments')

    unknown_out, _, unknown_status = run_cli(repo, 'walkthrough', 'unknown')
    expect(unknown_status.exitstatus).to eq(1)
    expect(JSON.parse(unknown_out)['error']).to eq('invalid_arguments')

    expect(File.exist?(lock_file_path(repo))).to be(true)
    expect(File.read(File.join(repo, 'calculator.rb'))).to eq("# instrumented\n")
  end

  it 'captures valid JSONL events on happy path, hides test stdout/stderr, and resets repository' do
    repo = create_clean_repo
    original_content = File.read(File.join(repo, 'calculator.rb'))
    begin_out, _, begin_status = run_cli(repo, 'walkthrough', 'begin')
    expect(begin_status.exitstatus).to eq(0)
    begin_payload = JSON.parse(begin_out)
    trace_path = begin_payload.fetch('trace_path')
    baseline_sha = begin_payload.fetch('baseline_sha')
    @created_traces << trace_path

    # Simulate in-place instrumentation and a target test script writing JSONL + stdout/stderr noise.
    File.write(File.join(repo, 'calculator.rb'), "# instrumented\n#{original_content}")
    script = <<~RUBY
      puts "TEST STDOUT NOISE"
      warn "TEST STDERR NOISE"
      File.open(#{trace_path.inspect}, "w") do |f|
        f.puts({ file: "calculator.rb", line: 2, label: "inputs", data: { a: 1, b: 2 } }.to_json)
        f.puts({ file: "calculator.rb", line: 2, label: "nullable", data: nil }.to_json)
        f.puts({ file: "calculator.rb", line: 2, label: "flag", data: false }.to_json)
        f.puts({ file: "calculator.rb", line: 2, label: "zero", data: 0 }.to_json)
      end
    RUBY
    test_cmd = "ruby -rjson -e #{Shellwords.escape(script)}"

    stdout, stderr, status = run_cli(repo, 'walkthrough', 'capture', '--cmd', test_cmd)

    expect(status.exitstatus).to eq(0), stderr
    expect(stderr).to be_empty
    result = JSON.parse(stdout)
    expect(result).to eq(
      'status' => 'ok',
      'exit_code' => 0,
      'truncated' => false,
      'truncation_reason' => nil,
      'skipped_lines' => 0,
      'events' => [
        { 'file' => 'calculator.rb', 'line' => 2, 'label' => 'inputs', 'data' => { 'a' => 1, 'b' => 2 } },
        { 'file' => 'calculator.rb', 'line' => 2, 'label' => 'nullable', 'data' => nil },
        { 'file' => 'calculator.rb', 'line' => 2, 'label' => 'flag', 'data' => false },
        { 'file' => 'calculator.rb', 'line' => 2, 'label' => 'zero', 'data' => 0 }
      ]
    )

    expect(git(repo, 'status', '--porcelain')).to be_empty
    expect(git(repo, 'rev-parse', 'HEAD')).to eq(baseline_sha)
    expect(File.read(File.join(repo, 'calculator.rb'))).to eq(original_content)
    expect(File.exist?(trace_path)).to be(false)
    expect(File.exist?(lock_file_path(repo))).to be(false)
  end

  it 'returns empty events when trace file is missing or empty and still resets repository' do
    repo = create_clean_repo
    original_content = File.read(File.join(repo, 'calculator.rb'))
    begin_out, = run_cli(repo, 'walkthrough', 'begin')
    trace_path = JSON.parse(begin_out).fetch('trace_path')
    @created_traces << trace_path

    File.write(File.join(repo, 'calculator.rb'), "# modified\n")
    stdout, stderr, status = run_cli(repo, 'walkthrough', 'capture', '--cmd', 'true')

    expect(status.exitstatus).to eq(0), stderr
    expect(JSON.parse(stdout)).to include('status' => 'ok', 'exit_code' => 0, 'events' => [])
    expect(git(repo, 'status', '--porcelain')).to be_empty
    expect(File.read(File.join(repo, 'calculator.rb'))).to eq(original_content)
    expect(File.exist?(lock_file_path(repo))).to be(false)
  end

  it 'returns test_failed with non-zero exit_code and partial events while still resetting repository' do
    repo = create_clean_repo
    original_content = File.read(File.join(repo, 'calculator.rb'))
    begin_out, = run_cli(repo, 'walkthrough', 'begin')
    begin_payload = JSON.parse(begin_out)
    trace_path = begin_payload.fetch('trace_path')
    baseline_sha = begin_payload.fetch('baseline_sha')
    @created_traces << trace_path

    File.write(File.join(repo, 'calculator.rb'), "# instrumented failing run\n")
    script = <<~RUBY
      File.write(#{trace_path.inspect}, { file: "calculator.rb", line: 1, label: "before_fail", data: [1, 2] }.to_json + "\\n")
      exit 2
    RUBY
    test_cmd = "ruby -rjson -e #{Shellwords.escape(script)}"

    stdout, stderr, status = run_cli(repo, 'walkthrough', 'capture', '--cmd', test_cmd)

    expect(status.exitstatus).to eq(0), stderr
    expect(stderr).to be_empty
    expect(JSON.parse(stdout)).to eq(
      'status' => 'test_failed',
      'exit_code' => 2,
      'truncated' => false,
      'truncation_reason' => nil,
      'skipped_lines' => 0,
      'events' => [
        { 'file' => 'calculator.rb', 'line' => 1, 'label' => 'before_fail', 'data' => [1, 2] }
      ]
    )
    expect(git(repo, 'status', '--porcelain')).to be_empty
    expect(git(repo, 'rev-parse', 'HEAD')).to eq(baseline_sha)
    expect(File.read(File.join(repo, 'calculator.rb'))).to eq(original_content)
    expect(File.exist?(trace_path)).to be(false)
    expect(File.exist?(lock_file_path(repo))).to be(false)
  end

  it 'skips malformed or incomplete JSONL lines with skipped_lines and still resets repository' do
    repo = create_clean_repo
    original_content = File.read(File.join(repo, 'calculator.rb'))
    begin_out, = run_cli(repo, 'walkthrough', 'begin')
    begin_payload = JSON.parse(begin_out)
    trace_path = begin_payload.fetch('trace_path')
    baseline_sha = begin_payload.fetch('baseline_sha')
    @created_traces << trace_path

    File.write(File.join(repo, 'calculator.rb'), "# resilient trace run\n")
    script = <<~RUBY
      File.write(#{trace_path.inspect}, [
        "not valid json",
        { file: "calculator.rb", line: 1, label: "missing_data" }.to_json,
        "[1, 2, 3]",
        { file: "calculator.rb", line: 2, label: "valid_one", data: { ok: true } }.to_json,
        { file: "calculator.rb", line: 3, label: "valid_two", data: 42 }.to_json
      ].join("\\n") + "\\n")
    RUBY
    test_cmd = "ruby -rjson -e #{Shellwords.escape(script)}"

    stdout, stderr, status = run_cli(repo, 'walkthrough', 'capture', '--cmd', test_cmd)

    expect(status.exitstatus).to eq(0), stderr
    expect(stderr).to be_empty
    expect(JSON.parse(stdout)).to eq(
      'status' => 'ok',
      'exit_code' => 0,
      'truncated' => false,
      'truncation_reason' => nil,
      'skipped_lines' => 3,
      'events' => [
        { 'file' => 'calculator.rb', 'line' => 2, 'label' => 'valid_one', 'data' => { 'ok' => true } },
        { 'file' => 'calculator.rb', 'line' => 3, 'label' => 'valid_two', 'data' => 42 }
      ]
    )
    expect(git(repo, 'status', '--porcelain')).to be_empty
    expect(git(repo, 'rev-parse', 'HEAD')).to eq(baseline_sha)
    expect(File.read(File.join(repo, 'calculator.rb'))).to eq(original_content)
    expect(File.exist?(trace_path)).to be(false)
    expect(File.exist?(lock_file_path(repo))).to be(false)
  end

  it 'exits 1 with stale_lock_present on second begin even if dirty, and abort restores baseline_sha' do
    repo = create_clean_repo
    original_content = File.read(File.join(repo, 'calculator.rb'))
    begin_out, _, begin_status = run_cli(repo, 'walkthrough', 'begin')
    expect(begin_status.exitstatus).to eq(0)
    begin_payload = JSON.parse(begin_out)
    baseline_sha = begin_payload.fetch('baseline_sha')
    trace_path = begin_payload.fetch('trace_path')
    @created_traces << trace_path

    File.write(File.join(repo, 'calculator.rb'), "# crash edit\n")
    File.write(trace_path, "partial\n")

    second_out, second_err, second_status = run_cli(repo, 'walkthrough', 'begin')
    expect(second_status.exitstatus).to eq(1)
    expect(second_err).to be_empty
    expect(JSON.parse(second_out)).to include(
      'error' => 'stale_lock_present',
      'baseline_sha' => baseline_sha
    )
    expect(File.exist?(lock_file_path(repo))).to be(true)

    abort_out, abort_err, abort_status = run_cli(repo, 'walkthrough', 'abort')
    expect(abort_status.exitstatus).to eq(0), abort_err
    expect(abort_err).to be_empty
    expect(JSON.parse(abort_out)).to eq('status' => 'aborted', 'baseline_sha' => baseline_sha)
    expect(git(repo, 'status', '--porcelain')).to be_empty
    expect(git(repo, 'rev-parse', 'HEAD')).to eq(baseline_sha)
    expect(File.read(File.join(repo, 'calculator.rb'))).to eq(original_content)
    expect(File.exist?(trace_path)).to be(false)
    expect(File.exist?(lock_file_path(repo))).to be(false)
  end

  it 'exits 1 with missing_lock or invalid_arguments on abort without altering repo' do
    repo = create_clean_repo
    File.write(File.join(repo, 'calculator.rb'), "# local edit\n")

    missing_out, missing_err, missing_status = run_cli(repo, 'walkthrough', 'abort')
    expect(missing_status.exitstatus).to eq(1)
    expect(missing_err).to be_empty
    expect(JSON.parse(missing_out)['error']).to eq('missing_lock')
    expect(File.read(File.join(repo, 'calculator.rb'))).to eq("# local edit\n")

    git(repo, 'checkout', '--', 'calculator.rb')
    begin_out, = run_cli(repo, 'walkthrough', 'begin')
    @created_traces << JSON.parse(begin_out).fetch('trace_path')

    extra_out, extra_err, extra_status = run_cli(repo, 'walkthrough', 'abort', 'extra')
    expect(extra_status.exitstatus).to eq(1)
    expect(extra_err).to be_empty
    expect(JSON.parse(extra_out)['error']).to eq('invalid_arguments')
    expect(File.exist?(lock_file_path(repo))).to be(true)
  end

  it 'terminates hanging process group on --timeout, returns timeout with partial events, and resets repo' do
    repo = create_clean_repo
    original_content = File.read(File.join(repo, 'calculator.rb'))
    begin_out, = run_cli(repo, 'walkthrough', 'begin')
    begin_payload = JSON.parse(begin_out)
    trace_path = begin_payload.fetch('trace_path')
    baseline_sha = begin_payload.fetch('baseline_sha')
    @created_traces << trace_path

    File.write(File.join(repo, 'calculator.rb'), "# hanging run\n")
    script = <<~RUBY
      File.write(#{trace_path.inspect}, { file: "calculator.rb", line: 1, label: "before_hang", data: { step: 1 } }.to_json + "\\n")
      exec("sh", "-c", "sleep 20 & wait")
    RUBY
    test_cmd = "ruby -rjson -e #{Shellwords.escape(script)}"

    started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    stdout, stderr, status = run_cli(repo, 'walkthrough', 'capture', '--timeout', '0.5', '--cmd', test_cmd)
    elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at

    expect(status.exitstatus).to eq(0), stderr
    expect(stderr).to be_empty
    expect(elapsed).to be < 5.0
    expect(JSON.parse(stdout)).to eq(
      'status' => 'timeout',
      'exit_code' => nil,
      'truncated' => false,
      'truncation_reason' => nil,
      'skipped_lines' => 0,
      'events' => [
        { 'file' => 'calculator.rb', 'line' => 1, 'label' => 'before_hang', 'data' => { 'step' => 1 } }
      ]
    )
    expect(git(repo, 'status', '--porcelain')).to be_empty
    expect(git(repo, 'rev-parse', 'HEAD')).to eq(baseline_sha)
    expect(File.read(File.join(repo, 'calculator.rb'))).to eq(original_content)
    expect(File.exist?(trace_path)).to be(false)
    expect(File.exist?(lock_file_path(repo))).to be(false)
  end

  it 'caps per-site hits at 5, total events at 50, and truncates oversized payloads' do
    repo = create_clean_repo
    begin_out, = run_cli(repo, 'walkthrough', 'begin')
    trace_path = JSON.parse(begin_out).fetch('trace_path')
    @created_traces << trace_path

    script = <<~RUBY
      File.open(#{trace_path.inspect}, "w") do |f|
        20.times do |i|
          f.puts({ file: "loop.rb", line: 10, label: "hit", data: { i: i } }.to_json)
        end
        60.times do |i|
          payload = i == 0 ? ("a" * 10_000) : { idx: i }
          f.puts({ file: "site_\#{i}.rb", line: 1, label: "step", data: payload }.to_json)
        end
      end
    RUBY
    test_cmd = "ruby -rjson -e #{Shellwords.escape(script)}"

    stdout, stderr, status = run_cli(repo, 'walkthrough', 'capture', '--cmd', test_cmd)

    expect(status.exitstatus).to eq(0), stderr
    result = JSON.parse(stdout)
    expect(result['status']).to eq('ok')
    expect(result['truncated']).to be(true)
    expect(result['truncation_reason']).to include(
      'per_site_limit_exceeded',
      'total_events_limit_exceeded',
      'payload_truncated'
    )
    expect(result['events'].length).to eq(50)
    loop_events = result['events'].select { |ev| ev['file'] == 'loop.rb' && ev['line'] == 10 }
    expect(loop_events.length).to eq(5)
    oversized = result['events'].find { |ev| ev['file'] == 'site_0.rb' }
    expect(oversized['data']).to be_a(String)
    expect(oversized['data']).to include('... [truncated, total 10002 chars]')
    expect(oversized['data'].length).to be < 2100
  end
end
