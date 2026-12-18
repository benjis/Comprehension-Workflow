# frozen_string_literal: true

require 'fileutils'
require 'open3'
require 'tmpdir'
require_relative '../skills/cw/runtime/lib/comprehension_workflow/artifacts'

RSpec.describe 'CW interaction commands' do
  around do |example|
    Dir.mktmpdir('cw-interaction') do |directory|
      @project = File.join(directory, 'project')
      @worktree = File.join(directory, 'linked workspace')
      Dir.mkdir(@project)
      example.run
    end
  end

  def route(*args, slice: nil)
    cli = File.expand_path('../bin/comprehension-artifacts', __dir__)
    selection = slice ? ['--slice', slice] : []
    environment = { 'HOME' => File.join(@project, 'home'), 'CW_PERSONAL_POLICY_DIR' => nil }
    output, error, status = Open3.capture3(environment, RbConfig.ruby, cli, '--project', @project, *selection,
                                           'interact', *args)
    expect(status).to be_success, error
    JSON.parse(output)
  end

  def save_slice(id, pending: false, project: @project)
    artifacts = ComprehensionWorkflow::Artifacts.new(project, id)
    artifacts.create('slice_id' => id, 'title' => id, 'goal' => 'Show an order', 'scope' => 'Order display',
                     'created_at' => '2026-12-09T00:00:00Z')
    artifacts.draft("# Show order\n\n## Goal & Scope\n\nShow the selected order.\n") if pending
    artifacts
  end

  def git(*args)
    output, status = Open3.capture2e('git', '-C', @project, *args)
    expect(status).to be_success, output
  end

  it 'shows the public commands and a full workflow before any records exist' do
    expect(ComprehensionWorkflow::Interaction::COMMANDS.keys).to contain_exactly(
      *%w[status design implement walkthrough learn policy version]
    )
    expect(route('version')).to eq('route' => 'version', 'version' => ComprehensionWorkflow::PackageVersion.read)
    state = route('status')
    expect(route).to eq(state)
    expect(state).to include('current' => 'Not Started', 'mode' => 'Idle')
    expect(state.fetch('phases').map { |phase| phase.fetch('label') }).to eq(
      ['Design', 'Design Review', 'Requirements', 'Test Preparation', 'Implementation', 'Independent Verification',
       'Verified Review', 'Completed']
    )
    expect(state.fetch('actions')).to include('cw design', 'cw walkthrough', 'cw learn', 'cw policy')
    expect(state.fetch('actions')).not_to include('cw start', 'cw init', 'cw help')
    expect(Dir.children(@project)).to be_empty
  end

  it 'rejects removed legacy commands (start, resume, refine, init, help)' do
    cli = File.expand_path('../bin/comprehension-artifacts', __dir__)
    %w[start resume refine init help].each do |legacy|
      output, error, status = Open3.capture3(RbConfig.ruby, cli, '--project', @project, 'interact', legacy)
      expect(status).not_to be_success
      expect(output).to be_empty
      expect(error).to include('Unknown CW command')
    end
  end

  it 'routes an explicit new slice via design to start and rejects implement before a slice exists' do
    expect(route('design', slice: 'new-orders')).to include('route' => 'start', 'slice_id' => 'new-orders')
    expect(route('design')).to include('route' => 'start')
    expect(route('implement')).to include('route' => 'unavailable')
    expect(Dir.children(@project)).to be_empty
  end

  it 'selects the checked pending review and gives only valid state-specific commands' do
    save_slice('order-display', pending: true)
    status = route('status')
    expect(route).to eq(status)
    expect(status).to include('slice_id' => 'order-display', 'current' => 'Design Review', 'mode' => 'Human Decision')
    expect(status.fetch('actions')).to include('Approve', 'Submit feedback')
    expect(status.fetch('actions')).not_to include('Reject with reason', 'Finish', 'Refine')
    expect(status.fetch('references')).to include('design' => include('version' => 'v1', 'path' => 'versions/v1/v1.md'))
    expect(route('implement')).to include('route' => 'resume')
    expect(route('design')).to include('route' => 'design_review')
  end

  it 'surfaces loaded_policies when entering design or implementation (including language policies)' do
    policy_dir = File.join(File.realpath(@project), '../policy-pkg')
    FileUtils.mkdir_p(File.join(policy_dir, 'policies/implementation'))
    design_file = File.realpath(File.join(policy_dir, 'policies/design.md').tap { |p| File.write(p, "# Design\n") })
    impl_file = File.realpath(File.join(policy_dir, 'policies/implementation.md').tap { |p| File.write(p, "# Impl\n") })
    ruby_file = File.realpath(File.join(policy_dir, 'policies/ruby_policy.md').tap { |p| File.write(p, "# Ruby\n") })

    cli = File.expand_path('../bin/comprehension-artifacts', __dir__)
    env = { 'HOME' => File.join(@project, 'home'), 'CW_PERSONAL_POLICY_DIR' => policy_dir }

    start_out, err, status = Open3.capture3(env, RbConfig.ruby, cli, '--project', @project, '--slice', 'p1',
                                            'interact', 'design')
    expect(status).to be_success, err
    expect(JSON.parse(start_out).fetch('loaded_policies')).to eq([design_file])

    slice = save_slice('p1', pending: true)
    approve_out, err, status = Open3.capture3(env, RbConfig.ruby, cli, '--project', @project,
                                              '--slice', slice.store.slice_id, 'approve')
    expect(status).to be_success, err
    expect(JSON.parse(approve_out).fetch('loaded_policies')).to contain_exactly(impl_file, ruby_file)

    FileUtils.rm_rf(policy_dir)
  end

  it 'requires selection when two slices are active and honors the selected one' do
    save_slice('first-order')
    save_slice('second-order', pending: true)
    status = route('status')
    expect(route).to eq(status)
    expect(status).to include('route' => 'select', 'current' => 'Select a slice')
    expect(status.fetch('slices').map { |entry| entry.fetch('slice_id') }).to eq(%w[first-order second-order])
    expect(route('status', slice: 'second-order')).to include('current' => 'Design Review')
    expect(route('design', slice: 'first-order')).to include('route' => 'design')
    walkthrough = route('walkthrough', 'Order#show')
    expect(walkthrough).to include('route' => 'walkthrough', 'arguments' => ['Order#show'])
    expect(walkthrough.fetch('policy')).to include('configured' => false, 'rules' => [])
    expect(walkthrough.fetch('next_guides')).to all(satisfy { |path| File.file?(path) })
  end

  it 'reports an integrity error without advancing or rewriting a damaged slice' do
    slice = save_slice('damaged', pending: true)
    slice.approve
    original = slice.store.read('versions/v1/v1.md')
    File.write(slice.store.path('versions/v1/v1.md'), 'damaged')
    status = route('status')
    expect(status).to include('current' => 'Integrity Error', 'mode' => 'Human Decision')
    expect(status.fetch('blocker')).to match(/Integrity error:.*SHA-256/)
    expect(route('implement')).to include('route' => 'unavailable')
    expect(slice.store.read('versions/v1/v1.md')).to eq('damaged')
    File.write(slice.store.path('versions/v1/v1.md'), original)
    File.unlink(slice.store.path('slice.json'))
    expect(route('status').fetch('blocker')).to match(/slice\.json is missing/)
  end

  it 'reports a misplaced file in the slice directory as an integrity error' do
    root = File.join(@project, '.comprehension-workflow/implementation-slices')
    FileUtils.mkdir_p(root)
    path = File.join(root, 'order-display')
    File.write(path, 'unrelated file')

    expect(route('status')).to include('current' => 'Integrity Error', 'slice_id' => 'order-display')
    expect(route('design', slice: 'order-display')).to include('route' => 'unavailable')
    expect(File.read(path)).to eq('unrelated file')
  end

  it 'finds a saved slice in a registered Git worktree from the original project' do
    git('init', '-b', 'main')
    git('-c', 'user.name=CW Test', '-c', 'user.email=cw@example.test', '-c', 'commit.gpgSign=false',
        '-c', "core.hooksPath=#{File::NULL}", 'commit', '--allow-empty', '-m', 'Baseline')
    git('worktree', 'add', '-b', 'feat/implementation/orders', @worktree)
    slice = save_slice('orders', pending: true, project: @worktree)

    expect(route('status')).to include('project' => slice.store.project, 'current' => 'Design Review')
    expect(route('implement', slice: 'orders')).to include('route' => 'resume', 'project' => slice.store.project)
    expect(route('design', slice: 'orders')).to include('route' => 'design_review', 'project' => slice.store.project)
    save_slice('separate-task')
    expect(route('status').fetch('slices')).to contain_exactly(
      include('slice_id' => 'orders', 'project' => slice.store.project),
      include('slice_id' => 'separate-task', 'project' => File.realpath(@project))
    )
  end

  it 'routes learning and setup independently of slice state and shows policy configuration without writing' do
    expected = { 'configured' => false, 'directory' => File.join(@project, 'home/.config/comprehension-workflow') }
    learn = route('learn', 'walkthrough: use a concrete trace')
    expect(learn).to include('route' => 'learn', 'arguments' => ['walkthrough: use a concrete trace'],
                             'existing_policies' => [])
    expect(learn.fetch('policy')).to include(expected)

    policy_dir = File.join(File.realpath(@project), '../learn-policy-pkg')
    FileUtils.mkdir_p(File.join(policy_dir, 'policies'))
    design_path = File.realpath(File.join(policy_dir, 'policies/design.md').tap do |p|
      File.write(p, "# Design\n#{'x' * 5000}\n")
    end)
    cli = File.expand_path('../bin/comprehension-artifacts', __dir__)
    out, err, status = Open3.capture3({ 'HOME' => File.join(@project, 'home'), 'CW_PERSONAL_POLICY_DIR' => policy_dir },
                                      RbConfig.ruby, cli, '--project', @project, 'interact', 'learn', 'Use tables')
    expect(status).to be_success, err
    preloaded = JSON.parse(out).fetch('existing_policies')
    expect(preloaded.first).to include('path' => design_path, 'truncated' => true)
    expect(preloaded.first.fetch('content').bytesize).to be <= 4096
    FileUtils.rm_rf(policy_dir)
    expect(route('policy', 'walkthrough').fetch('policy')).to include(expected.merge('rules' => []))
    expect(route('policy', 'init')).to include('route' => 'init')
    expect(route('policy', 'init').fetch('policy')).to include(expected)
    expect(Dir.children(@project)).to be_empty
  end

  it 'keeps obsolete Focus, completion, and legacy review commands outside the public interaction' do
    cli = File.expand_path('../bin/comprehension-artifacts', __dir__)
    %w[prepare-focus-review capture-comprehension serve-completion-review completion-answer
       serve-review design-index review decision
       implementation-escalations record-implementation-discovery].each do |command|
      output, error, status = Open3.capture3(RbConfig.ruby, cli, '--project', @project, '--slice', 'example', command)
      expect(status).not_to be_success
      expect(output).to be_empty
      expect(error).to include('Unknown command')
    end
    expect(Dir.children(@project)).to be_empty
  end
end
