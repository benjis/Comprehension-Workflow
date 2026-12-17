# frozen_string_literal: true

require 'fileutils'
require 'json'
require 'open3'
require 'rbconfig'
require 'tmpdir'

RSpec.describe 'personal-policy' do
  let(:cli) { File.expand_path('../bin/comprehension-artifacts', __dir__) }
  let(:project) { File.join(@workspace, 'target project') }
  let(:package) { File.join(@workspace, 'personal preferences') }
  let(:policy_home) { File.join(@workspace, 'home') }
  let(:default_package) { File.join(policy_home, '.config/comprehension-workflow') }

  around do |example|
    Dir.mktmpdir('cw-personal-policy') do |workspace|
      @workspace = File.realpath(workspace)
      example.run
    end
  end

  before { FileUtils.mkdir_p(project) }

  def query(*args, directory: nil, executable: cli, input: '')
    Open3.capture3({ 'HOME' => policy_home, 'CW_PERSONAL_POLICY_DIR' => directory }, RbConfig.ruby, executable,
                   '--project', project, '--slice', 'example', 'personal-policy', *args,
                   chdir: @workspace, stdin_data: input)
  end

  def write_policy(name, content)
    path = File.join(package, 'policies', "#{name}.md")
    FileUtils.mkdir_p(File.dirname(path))
    File.binwrite(path, content)
    path
  end

  def selected(*, **)
    output, error, status = query(*, **)
    expect(status).to be_success, error
    expect(error).to be_empty
    JSON.parse(output)
  end

  it 'uses defaults in both phases when no personal package is configured' do
    expect(selected('design')).to eq([])
    expect(selected('implementation', 'ruby')).to eq([])
    expect(Dir.children(project)).to be_empty
  end

  it 'reads only the design policy before drafting' do
    content = "# Design\nPrefer compact data shape tables.\n"
    design = write_policy('design', content)
    write_policy('implementation', "\xFF".b)
    write_policy('ruby', "\xFF".b)

    expect(selected('design', directory: package)).to eq([{ 'path' => design, 'content' => content }])
  end

  it 'selects only the personal walkthrough policy through the Workflow CLI' do
    content = "# Walkthrough\nTrace state changes with concrete values.\n"
    walkthrough = write_policy('walkthrough', content)
    %w[design implementation ruby].each { |policy| write_policy(policy, "\xFF".b) }

    expect(selected('walkthrough', directory: package)).to eq([{ 'path' => walkthrough, 'content' => content }])
  end

  it 'loads general implementation and requested language policies from a project-relative package' do
    implementation = "# Implementation\nPrefer names that describe the units.\n"
    ruby = "# Ruby\nPrefer explicit business branches.\n"
    general_path = write_policy('implementation', implementation)
    ruby_path = write_policy('ruby', ruby)
    write_policy('design', "\xFF".b)
    write_policy('javascript', "\xFF".b)
    relative = '../personal preferences'
    expected = [{ 'path' => general_path, 'content' => implementation }, { 'path' => ruby_path, 'content' => ruby }]

    expect(selected('implementation', 'ruby', 'python', 'ruby', directory: relative)).to eq(expected)
    expect(selected('implementation', directory: relative)).to eq(expected.first(1))
  end

  it 'reports a missing configured directory without writing artifacts or creating the package' do
    output, error, status = query('design', directory: package)

    expect(status).not_to be_success
    expect(output).to be_empty
    expect(error).to include('CW_PERSONAL_POLICY_DIR', package, 'policies')
    expect(File).not_to exist(package)
    expect(Dir.children(project)).to be_empty
  end

  it 'reports a selected file that cannot be read as Markdown without printing partial results' do
    write_policy('implementation', '# Clear code')
    ruby = write_policy('ruby', "\xFF".b)
    output, error, status = query('implementation', 'ruby', directory: package)

    expect(status).not_to be_success
    expect(output).to be_empty
    expect(error).to include(ruby, 'valid UTF-8')
  end

  it 'rejects language arguments that could select a file from another phase or directory' do
    ['design', '../design'].each do |language|
      output, error, status = query('implementation', language, directory: package)

      expect(status).not_to be_success
      expect(output).to be_empty
      expect(error).to include('lowercase language names')
    end
  end

  it 'returns a conflicting preference as authoring input and preserves the source file' do
    conflict = "# Implementation\nReturn a nullable fee instead of the approved SettlementOutcome record.\n"
    path = write_policy('implementation', conflict)

    expect(selected('implementation', directory: package)).to eq([{ 'path' => path, 'content' => conflict }])
    expect(File.read(path)).to eq(conflict)
    expect(Dir.children(project)).to be_empty
  end

  it 'loads a configured policy package through the public skill launcher' do
    write_policy('design', "# Design\nPrefer compact tables.\n")
    impl_rule = "# Implementation\nFor a simple formatter, prefer a direct return value.\n"
    write_policy('implementation', impl_rule)
    write_policy('ruby', "# Ruby\nPrefer explicit business branches.\n")
    executable = File.expand_path('../skills/cw/runtime/bin/comprehension-artifacts', __dir__)
    design = selected('design', directory: package, executable:)
    implementation = selected('implementation', 'ruby', directory: package, executable:)

    expect(design.map { |file| File.basename(file.fetch('path')) }).to eq(['design.md'])
    expect(implementation.map { |file| File.basename(file.fetch('path')) }).to eq(%w[implementation.md ruby.md])
    expect(implementation.first.fetch('content')).to include('For a simple formatter, prefer a direct return value')
  end

  def propose(target, operation, content)
    request = { 'target' => "policies/#{target}.md", 'operation' => operation, 'content' => content }
    selected('propose', directory: package, input: JSON.generate(request))
  end

  def apply(digest, directory: package)
    query('apply', digest, directory: directory)
  end

  it 'leaves a proposal untouched until its exact digest is accepted' do
    path = write_policy('ruby', "# Ruby\n")
    proposal = propose('ruby', 'add', "# Ruby\nPrefer explicit outcomes.\n")
    sha = proposal.fetch('approval_sha256')
    pending = File.join(package, '.pending', "#{sha}.json")
    expect(proposal).to include('path' => path, 'before' => "# Ruby\n")
    expect(proposal.fetch('diff')).to include('--- a/policies/ruby.md', '+Prefer explicit outcomes.')
    expect(File).to be_file(pending)
    expect(File.read(path)).to eq("# Ruby\n")

    inspect_report = selected('inspect', directory: package)
    expect(inspect_report.fetch('files')).to eq([path])
    expect(inspect_report.fetch('ignored_files')).to be_empty

    _, error, status = apply('0' * 64)
    expect(status).not_to be_success
    expect(error).to match(/approval/i)
    expect(File.read(path)).to eq("# Ruby\n")

    output, error, status = apply(sha)
    expect(status).to be_success, error
    expect(JSON.parse(output)).to include('path' => path, 'operation' => 'add')
    expect(File.read(path)).to eq(proposal.fetch('content'))
    expect(File).not_to exist(pending)
  end

  it 'applies all five approved edit operations to the Personal Design Policy' do
    unchanged = write_policy('implementation', "# General\nKeep units visible.\n")
    path = write_policy('design', "Use tables.\nDescribe fields.\nKeep examples brief.\n")
    edits = {
      'add' => "Use tables.\nDescribe fields.\nKeep examples brief.\nName material assumptions.\n",
      'clarify' => "Use typed tables.\nDescribe fields.\nKeep examples brief.\nName material assumptions.\n",
      'replace' => "Use typed tables.\nDescribe fields.\nShow one representative value.\nName material assumptions.\n",
      'consolidate' => "Use typed tables with meanings.\nShow one representative value.\nName material assumptions.\n",
      'retire' => "Use typed tables with field meanings.\nName material assumptions.\n"
    }
    edits.each do |operation, content|
      proposal = propose('design', operation, content)
      _, error, status = apply(proposal.fetch('approval_sha256'))
      expect(status).to be_success, error
      expect(File.read(path)).to eq(content)
      expect(File.read(unchanged)).to eq("# General\nKeep units visible.\n")
    end
  end

  it 'reports a Design Policy that becomes unavailable between proposal and apply' do
    path = write_policy('design', 'Use compact tables.')
    proposal = propose('design', 'clarify', 'Use compact typed tables.')
    moved = "#{path}.saved"
    File.rename(path, moved)
    Dir.mkdir(path)

    output, error, status = apply(proposal.fetch('approval_sha256'))
    expect(status).not_to be_success
    expect(output).to be_empty
    expect(error).to include(path, 'expected a regular policy file')
    expect(File.read(moved)).to eq('Use compact tables.')
    expect(Dir.children(path)).to be_empty
  end

  it 'withholds an approved edit when the file changed or the configured package moved' do
    path = write_policy('design', 'Use compact tables.')
    proposal = propose('design', 'clarify', 'Use compact typed tables.')
    File.write(path, 'Preserve this concurrent edit.')

    _, error, status = apply(proposal.fetch('approval_sha256'))
    expect(status).not_to be_success
    expect(error).to match(/changed.*proposal/i)
    expect(File.read(path)).to eq('Preserve this concurrent edit.')

    moved = "#{package} moved"
    File.rename(package, moved)
    _, error, status = apply(proposal.fetch('approval_sha256'), directory: moved)
    expect(status).not_to be_success
    expect(error).to match(/approval|target/i)
    expect(File.read(File.join(moved, 'policies/design.md'))).to eq('Preserve this concurrent edit.')
  end

  it 'proposes a missing policy file without creating it and can add it after acceptance' do
    write_policy('design', 'Use short examples.')
    proposal = propose('ruby', 'add', 'Prefer explicit business branches.')
    path = File.join(package, 'policies/ruby.md')
    expect(proposal).to include('before' => nil)
    expect(File).not_to exist(path)

    _, error, status = apply(proposal.fetch('approval_sha256'))
    expect(status).to be_success, error
    expect(File.read(path)).to eq('Prefer explicit business branches.')
  end

  it 'supports rule append mode and propose --init for unconfigured packages' do
    request = { 'target' => 'policies/design.md', 'operation' => 'add', 'rule' => '- Prefer contract tables.' }
    proposal = selected('propose', '--init', directory: package, input: JSON.generate(request))
    expect(proposal.fetch('diff')).to include('+- Prefer contract tables.')
    expect(File.read(File.join(package, 'policies/design.md'))).to eq("# Design\n")

    output, error, status = apply(proposal.fetch('approval_sha256'))
    expect(status).to be_success, error
    expect(JSON.parse(output)).to include('status' => 'applied')
    expect(File.read(File.join(package, 'policies/design.md'))).to eq("# Design\n- Prefer contract tables.\n")
  end

  context 'with the standalone Walkthrough launcher' do
    let(:launcher) do
      File.expand_path('../skills/cw/runtime/bin/comprehension-artifacts', __dir__)
    end

    def standalone(*args, directory: nil, data: nil)
      input = data ? JSON.generate(data) : ''
      Open3.capture3({ 'HOME' => policy_home, 'CW_PERSONAL_POLICY_DIR' => directory }, RbConfig.ruby, launcher,
                     '--project', project, 'personal-policy', *args, chdir: @workspace, stdin_data: input)
    end

    def standalone_result(*, **)
      output, stderr, status = standalone(*, **)
      expect(status).to be_success, stderr
      expect(stderr).to be_empty
      JSON.parse(output)
    end

    it 'loads defaults without a slice or a walkthrough file and reports an inaccessible configured package' do
      expect(standalone_result('walkthrough')).to eq([])
      output, error, status = standalone('walkthrough', directory: package)
      expect(status).not_to be_success
      expect(output).to be_empty
      expect(error).to include('CW_PERSONAL_POLICY_DIR', package)
      expect(File).not_to exist(package)
      write_policy('design', '# Design only')
      expect(standalone_result('walkthrough', directory: package)).to eq([])
      expect(Dir.children(project)).to be_empty
    end

    it 'inspects an empty configuration without writes and initializes the default location on request' do
      expect(standalone_result('inspect')).to include('configured' => false, 'source' => 'default',
                                                      'directory' => default_package, 'files' => [])
      expect(File).not_to exist(policy_home)

      setup = standalone_result('init')
      paths = %w[design implementation walkthrough].map { |name| File.join(default_package, 'policies', "#{name}.md") }
      expect(setup).to include('configured' => true, 'directory' => default_package, 'created' => paths)
      first = paths.to_h { |path| [path, File.read(path)] }
      expect(first.values).to eq(["# Design\n", "# Implementation\n", "# Walkthrough\n"])
      File.write(paths.last, "Trace state changes.\n")

      expect(selected('walkthrough')).to eq([{ 'path' => paths.last, 'content' => "Trace state changes.\n" }])
      expect(standalone_result('init').fetch('created')).to be_empty
      expect(standalone_result('inspect', 'walkthrough').fetch('rules'))
        .to eq([{ 'path' => paths.last, 'content' => "Trace state changes.\n" }])
      expect(Dir.children(project)).to be_empty
    end

    it 'gives an environment override precedence and preserves existing policy bytes during setup' do
      standalone_result('init')
      design = write_policy('design', "# Custom\n")
      config = standalone_result('init', directory: package)
      expect(config).to include('configured' => true, 'directory' => package, 'source' => 'environment')
      expect(config.fetch('created')).to contain_exactly(File.join(package, 'policies/implementation.md'),
                                                         File.join(package, 'policies/walkthrough.md'))
      expect(File.read(design)).to eq("# Custom\n")
      expect(standalone_result('inspect', 'design', directory: '../personal preferences').fetch('rules'))
        .to eq([{ 'path' => design, 'content' => "# Custom\n" }])
      expect(File.read(File.join(default_package, 'policies/design.md'))).to eq("# Design\n")
    end

    it 'reports missing directories and unreadable rules through read-only inspection' do
      missing = standalone_result('inspect', directory: package)
      expect(missing).to include('directory' => package, 'source' => 'environment', 'configured' => true)
      expect(missing.fetch('errors').join).to include('policies')
      expect(File).not_to exist(package)
      path = write_policy('ruby', "\xFF".b)
      report = standalone_result('inspect', 'implementation', 'ruby', directory: package)
      expect(report.fetch('applies_to').fetch('implementation')).to include(path)
      expect(report.fetch('errors').join).to include(path, 'valid UTF-8')
      expect(File.binread(path)).to eq("\xFF".b)
    end

    it 'uses approved shared edits without a workflow and keeps other policies separate' do
      design = write_policy('design', '# Design')
      write_policy('ruby', "\xFF".b)
      path = File.join(package, 'policies/walkthrough.md')
      edits = {
        'add' => "Use diagrams for retries.\nTrace pending items.\n",
        'clarify' => "Use diagrams for long retry flows.\nTrace pending items.\n",
        'replace' => "Use tables for long retry flows.\nTrace pending items.\n",
        'consolidate' => "Use a trace table for long retry flows.\n",
        'retire' => ''
      }
      previous = nil
      edits.each do |operation, content|
        request = { 'target' => 'policies/walkthrough.md', 'operation' => operation, 'content' => content }
        proposal = standalone_result('propose', directory: package, data: request)
        expect(proposal).to include('before' => previous)
        expect(File.exist?(path) ? File.binread(path) : nil).to eq(previous)
        _, error, rejected = standalone('apply', '0' * 64, directory: package)
        expect(rejected).not_to be_success
        expect(error).to include('approval digest')

        applied = standalone_result('apply', proposal.fetch('approval_sha256'), directory: package)
        expect(applied).to include('path' => path, 'operation' => operation, 'status' => 'applied')
        expect(standalone_result('walkthrough', directory: package)).to eq([{ 'path' => path, 'content' => content }])
        expect(File.read(design)).to eq('# Design')
        previous = content
      end
      expect(Dir.children(project)).to be_empty
    end

    it 'auto-discovers layered phase/language policies, surfaces ignored_files, and applies subdir proposals' do
      design_main = write_policy('design', "# Design\n")
      design_extra = write_policy('design/tables', "# Tables\n")
      impl_main = write_policy('implementation', "# Impl\n")
      impl_extra = write_policy('implementation/naming', "# Naming\n")
      ruby_main = write_policy('ruby', "# Ruby\n")
      ruby_prefixed = write_policy('ruby_policy', "# Ruby Policy\n")
      ruby_nested = write_policy('implementation/ruby/style', "# Ruby Style\n")
      ignored = write_policy('README', "# Notes\n")

      expect(selected('design', directory: package).map { |entry| entry.fetch('path') })
        .to eq([design_main, design_extra])
      expect(selected('implementation', directory: package).map { |entry| entry.fetch('path') })
        .to eq([impl_main, impl_extra])
      expect(selected('implementation', 'ruby', directory: package).map { |entry| entry.fetch('path') })
        .to eq([impl_main, impl_extra, ruby_main, ruby_prefixed, ruby_nested])

      report = standalone_result('inspect', directory: package)
      expect(report.fetch('ignored_files')).to eq([ignored])
      expect(report.dig('applies_to', 'implementation'))
        .to contain_exactly(impl_main, impl_extra, ruby_main, ruby_prefixed, ruby_nested)

      target = 'policies/implementation/ruby/extra.md'
      payload = { 'target' => target, 'operation' => 'add', 'content' => "# Extra\n" }
      proposal = standalone_result('propose', directory: package, data: payload)
      applied = standalone_result('apply', proposal.fetch('approval_sha256'), directory: package)
      expect(applied).to include('status' => 'applied', 'path' => File.join(package, target))
      expect(File.read(File.join(package, target))).to eq("# Extra\n")
    end
  end
end
