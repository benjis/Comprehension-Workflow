# frozen_string_literal: true

require 'tmpdir'
require_relative '../lib/comprehension_workflow/artifacts'
require_relative '../lib/comprehension_workflow/slice_git'

RSpec.describe ComprehensionWorkflow::SliceGit do
  around do |example|
    Dir.mktmpdir do |directory|
      directory = File.realpath(directory)
      @repo = File.join(directory, 'repo')
      @worktree = File.join(directory, 'checkout')
      FileUtils.mkdir_p(@repo)
      example.run
    end
  end

  let(:store) { ComprehensionWorkflow::ArtifactStore.new(@repo, 'contact-importer') }
  let(:workspace) { described_class.new(store) }
  let(:branch) { 'feat/implementation/contact-importer' }

  def git(*args, project: @repo)
    stdout, status = Open3.capture2e('git', '-C', project, *args)
    raise stdout unless status.success?

    stdout.strip
  end

  def repository
    git('init', '-qb', 'integration')
    git('-c', 'user.name=Fixture', '-c', 'user.email=fixture@example.test', '-c', 'commit.gpgsign=false',
        '-c', 'core.hooksPath=/dev/null', 'commit', '--allow-empty', '-qm', 'Base')
  end

  it 'prefers a Git worktree from the configured remote default and preserves a dirty starting checkout' do
    repository
    base = git('rev-parse', 'HEAD')
    git('update-ref', 'refs/remotes/origin/integration', base)
    git('symbolic-ref', 'refs/remotes/origin/HEAD', 'refs/remotes/origin/integration')
    git('switch', '-qc', 'unrelated')
    File.write(File.join(@repo, 'note'), 'staged')
    git('add', 'note')
    File.write(File.join(@repo, 'note'), 'unstaged too')
    before = git('status', '--porcelain=v1')

    result = workspace.prepare(@worktree)
    expect(result).to eq('kind' => 'git_commit', 'branch' => branch, 'project' => @worktree)
    expect(git('rev-parse', 'HEAD', project: @worktree)).to eq(base)
    expect(git('branch', '--show-current', project: @worktree)).to eq(branch)
    expect(git('branch', '--show-current')).to eq('unrelated')
    expect(git('status', '--porcelain=v1')).to eq(before)
    expect(git('show', ':note')).to eq('staged')
    expect(File.read(File.join(@repo, 'note'))).to eq('unstaged too')
  end

  it 'reuses an existing branch tip and reports a conflict when checked out elsewhere' do
    repository
    git('branch', branch)
    tip = git('rev-parse', branch)
    expect(workspace.prepare(@worktree)).to include('branch' => branch)
    expect(git('rev-parse', 'HEAD', project: @worktree)).to eq(tip)
    expect(workspace.prepare("#{@worktree}-other")).to include('fallback' => 'file_manifest',
                                                               'existing_worktree' => @worktree)
    existing = ComprehensionWorkflow::ArtifactStore.new(@worktree, 'contact-importer')
    expect(described_class.new(existing).prepare("#{@worktree}-other")).to include('project' => @worktree)
    expect(File.exist?("#{@worktree}-other")).to be false
  end

  it 'requires a known base for a new branch and honors an explicit integration branch' do
    repository
    expect(workspace.prepare(@worktree)).to include('fallback' => 'file_manifest', 'reason' => /unclear/)
    expect(workspace.prepare(@worktree, 'integration')).to include('branch' => branch)
  end

  it 'falls back outside Git and when a slice already has records in the starting checkout' do
    expect(workspace.prepare(@worktree)).to include('fallback' => 'file_manifest', 'reason' => /usable Git/)
    repository
    store.synchronize { store.save('slice.json', '{}') }
    expect(workspace.prepare(@worktree, 'integration')).to include('fallback' => 'file_manifest', 'reason' => /records/)
    expect(store.read('slice.json')).to eq('{}')
    expect(File.exist?(@worktree)).to be false
  end
end
