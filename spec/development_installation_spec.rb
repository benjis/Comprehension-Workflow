# frozen_string_literal: true

require 'fileutils'
require 'json'
require 'open3'
require 'rbconfig'
require 'tmpdir'

RSpec.describe 'Development Skill installation' do
  let(:checkout) { File.realpath('..', __dir__) }
  let(:destination) { File.join(@project, '.agents/skills/cw-dev') }

  around do |example|
    Dir.mktmpdir('cw-dev-install') do |directory|
      @source, @project, @home = %w[source project home].map do |name|
        File.realpath(FileUtils.mkdir_p(File.join(directory, name)).first)
      end
      FileUtils.cp_r(Dir.glob('{bin,scripts,skills,VERSION,CHANGELOG.md}', base: checkout)
                         .map { |path| File.join(checkout, path) }, @source)
      git('init', '-q', '-b', 'dogfood')
      git('add', '.')
      git('-c', 'user.name=Test', '-c', 'user.email=test@example.test', 'commit', '-qm', 'Package source')
      example.run
    end
  end

  def git(*args)
    output, status = Open3.capture2e('git', '-C', @source, *args)
    expect(status).to be_success, output
    output.strip
  end

  def run_command(name, *args)
    Open3.capture3({ 'HOME' => @home }, RbConfig.ruby, File.join(@source, "bin/dev-#{name}"), *args,
                   chdir: @project)
  end

  def install
    output, error, status = run_command('install', @project)
    expect(status).to be_success, error
    output
  end

  def provenance
    JSON.parse(File.read(File.join(destination, 'DEV-BUILD')))
  end

  def contents(path)
    Dir.glob('**/*', File::FNM_DOTMATCH, base: path).filter_map do |relative|
      file = File.join(path, relative)
      [relative, File.binread(file)] if File.file?(file)
    end.to_h
  end

  it 'installs a verified, independently runnable project-local bundle' do
    expect(install).to include(@project, 'cw-dev', git('rev-parse', 'HEAD'), provenance.fetch('content_sha256'))
    bundle = contents(destination)
    expect(bundle.fetch('SKILL.md')).to include("name: cw-dev\n", 'relative to this SKILL.md')
    guide = bundle.fetch('references/interaction.md')
    expect(guide).to include('/installed/cw-dev/runtime/bin/comprehension-artifacts')
    expect(bundle.fetch('references/implementation-workflow.md')).not_to include('/installed/cw/')
    expect(bundle.keys).to include('assets/design-draft.md', 'runtime/lib/comprehension_workflow/artifacts.rb')

    output, status = Open3.capture2e('shasum', '-a', '256', '-c', 'SHA256SUMS', chdir: destination)
    expect(status).to be_success, output
    launcher = File.join(destination, 'runtime/bin/comprehension-artifacts')
    output, status = Open3.capture2(RbConfig.ruby, launcher, '--version', chdir: @project)
    expect(status).to be_success
    expect(output).to eq(File.read(File.join(@source, 'VERSION')))
    expect(provenance).to include('skill' => 'cw-dev', 'source_branch' => 'dogfood', 'working_tree_dirty' => false)
  end

  it 'replaces the current bundle with tracked and untracked source changes' do
    install
    previous = provenance
    File.write(File.join(@source, 'skills/cw/references/design.md'), "\nDevelopment-only design note.\n", mode: 'a')
    File.write(File.join(@source, 'skills/cw/runtime/lib/comprehension_workflow/dev_trace.rb'),
               "# Untracked runtime source\n")
    install

    bundle = contents(destination)
    expect(bundle.fetch('references/design.md')).to include('Development-only design note.')
    expect(bundle).to include('runtime/lib/comprehension_workflow/dev_trace.rb' => "# Untracked runtime source\n")
    expect(provenance).to include('source_commit' => previous.fetch('source_commit'), 'working_tree_dirty' => true)
    expect(provenance.fetch('content_sha256')).not_to eq(previous.fetch('content_sha256'))
    expect(Dir.children(File.join(@project, '.agents'))).to eq(['skills'])
    expect(Dir.children(File.dirname(destination))).to eq(['cw-dev'])
  end

  it 'keeps the previous valid bundle when a new build fails validation' do
    install
    before = contents(destination)
    path = File.join(@source, 'skills/cw/SKILL.md')
    File.write(path, File.read(path).sub('name: cw', 'name: some-other-skill'))

    _, error, status = run_command('install', @project)
    expect(status).not_to be_success
    expect(error).to include('Expected the source Skill metadata to name cw')
    expect(contents(destination)).to eq(before)
    expect(Dir.children(File.join(@project, '.agents'))).to eq(['skills'])
  end

  it 'protects an unmanaged installation from both commands' do
    FileUtils.mkdir_p(destination)
    unmanaged = File.join(destination, 'SKILL.md')
    File.write(unmanaged, 'Other developer Skill')

    %w[install uninstall].each do |command|
      _, error, status = run_command(command, @project)
      expect(status).not_to be_success
      expect(error).to include('not managed by bin/dev-install')
    end

    expect(File.read(unmanaged)).to eq('Other developer Skill')
  end

  it 'removes only the verified managed package and can repeat cleanup' do
    stable = File.join(@home, '.agents/skills/cw')
    other = File.join(@project, '.agents/skills/other')
    [stable, other].each do |path|
      FileUtils.mkdir_p(path)
      File.write(File.join(path, 'SKILL.md'), 'Existing Skill')
    end
    lockfile = File.join(@project, 'skills-lock.json')
    File.write(lockfile, '{"skills":{"other":{"source":"elsewhere"}}}')
    install

    2.times do
      _, error, status = run_command('uninstall', @project)
      expect(status).to be_success, error
      expect(File).not_to be_exist(destination)
    end

    [stable, other].each { |path| expect(contents(path)).to eq('SKILL.md' => 'Existing Skill') }
    expect(File.read(lockfile)).to include('"other"')
  end

  it 'rejects a project Skill directory linked to the user-wide Skills directory' do
    global = FileUtils.mkdir_p(File.join(@home, '.agents/skills')).first
    File.symlink(File.dirname(global), File.join(@project, '.agents'))

    _, error, status = run_command('install', @project)
    expect(status).not_to be_success
    expect(error).to include('expected a real directory')
    expect(Dir.children(global)).to be_empty
  end

  it 'rejects unmanaged contents added inside a previously managed bundle' do
    install
    extra = File.join(destination, 'notes.md')
    File.write(extra, 'Keep this local note.')

    %w[install uninstall].each do |command|
      _, error, status = run_command(command, @project)
      expect(status).not_to be_success
      expect(error).to include('integrity check failed')
    end

    expect(File.read(extra)).to eq('Keep this local note.')
  end

  it 'requires an explicit target for both operations and rejects the home directory' do
    %w[install uninstall].each do |command|
      _, error, status = run_command(command)
      expect(status).not_to be_success
      expect(error).to include('<target-project-path>')

      _, error, status = run_command(command, @home)
      expect(status).not_to be_success
      expect(error).to include('outside the user-wide Skills directory')
    end

    expect(Dir.children(@home)).to be_empty
  end
end
