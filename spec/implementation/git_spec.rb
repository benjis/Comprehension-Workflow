# frozen_string_literal: true

require 'open3'
require 'tmpdir'
require_relative '../../skills/cw/runtime/lib/comprehension_workflow/artifact_store'
require_relative '../../skills/cw/runtime/lib/comprehension_workflow/implementation/git'

RSpec.describe ComprehensionWorkflow::Implementation::Git do
  around do |example|
    Dir.mktmpdir('comprehension-git-spec') do |directory|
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
  let(:error) { ComprehensionWorkflow::ArtifactError }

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

  it 'switches to a new slice branch in the current checkout and ignores untracked cw directories' do
    repository
    base = git('rev-parse', 'HEAD')
    git('update-ref', 'refs/remotes/origin/integration', base)
    git('symbolic-ref', 'refs/remotes/origin/HEAD', 'refs/remotes/origin/integration')
    git('switch', '-qc', 'unrelated')
    FileUtils.mkdir_p(File.join(@repo, '.agents', 'skills', 'cw-dev'))
    File.write(File.join(@repo, '.agents', 'skills', 'cw-dev', 'SKILL.md'), 'skill')
    FileUtils.mkdir_p(File.join(@repo, '.comprehension-workflow'))
    File.write(File.join(@repo, '.comprehension-workflow', 'note.txt'), 'local')

    result = workspace.prepare
    expect(result).to eq('kind' => 'git_commit', 'branch' => branch, 'project' => @repo)
    expect(git('rev-parse', 'HEAD')).to eq(base)
    expect(git('branch', '--show-current')).to eq(branch)
    expect(workspace.prepare).to eq(result)
  end

  it 'reuses an existing branch tip and raises an error when checked out in another worktree' do
    repository
    git('branch', branch)
    tip = git('rev-parse', branch)
    expect(workspace.prepare).to eq('kind' => 'git_commit', 'branch' => branch, 'project' => @repo)
    expect(git('rev-parse', 'HEAD')).to eq(tip)
    expect(git('branch', '--show-current')).to eq(branch)

    git('worktree', 'add', '-q', '--detach', @worktree, 'integration')
    other = described_class.new(ComprehensionWorkflow::ArtifactStore.new(@worktree, 'contact-importer'))
    expect { other.prepare }.to raise_error(error, /already checked out.*#{Regexp.escape(@repo)}/)
  end

  it 'rejects dirty working trees including other untracked files and tracked changes' do
    repository
    File.write(File.join(@repo, 'untracked.rb'), 'puts :hi')
    expect { workspace.prepare('integration') }.to raise_error(error, /uncommitted changes/)

    File.delete(File.join(@repo, 'untracked.rb'))
    File.write(File.join(@repo, 'tracked.rb'), 'v1')
    git('add', 'tracked.rb')
    git('-c', 'user.name=Fixture', '-c', 'user.email=fixture@example.test', '-c', 'commit.gpgsign=false',
        '-c', 'core.hooksPath=/dev/null', 'commit', '-qm', 'Add tracked')
    File.write(File.join(@repo, 'tracked.rb'), 'v2')
    expect { workspace.prepare('integration') }.to raise_error(error, /uncommitted changes/)
  end

  it 'requires a known base for a new branch and honors an explicit integration branch' do
    repository
    expect { workspace.prepare }.to raise_error(error, /integration branch is unclear/)
    expect(workspace.prepare('integration')).to include('branch' => branch, 'project' => @repo)
  end

  it 'raises clear errors outside Git and when a slice already has records in the starting checkout' do
    expect { workspace.prepare }.to raise_error(error, /usable Git worktree/)
    repository
    store.synchronize { store.save('slice.json', '{}') }
    expect { workspace.prepare('integration') }.to raise_error(error, /already has records/)
    expect(store.read('slice.json')).to eq('{}')
  end
end
