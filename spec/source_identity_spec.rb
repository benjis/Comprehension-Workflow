# frozen_string_literal: true

require 'tmpdir'
require_relative '../lib/comprehension_workflow/artifacts'

RSpec.describe ComprehensionWorkflow::SourceIdentity do
  around do |example|
    Dir.mktmpdir('comprehension-source-spec') do |project|
      @project = project
      example.run
    end
  end

  let(:store) { ComprehensionWorkflow::ArtifactStore.new(@project, 'source') }
  let(:identity) { described_class.new(store) }

  def git(*args)
    stdout, status = Open3.capture2e('git', '-C', @project, *args)
    raise stdout unless status.success?

    stdout.strip
  end

  it 'checks a full commit ID and detects changed or untracked source in scope' do
    git('init', '-q')
    FileUtils.mkdir_p(File.join(@project, 'lib'))
    path = File.join(@project, 'lib/source.rb')
    File.write(path, "value = 42\n")
    git('add', 'lib/source.rb')
    git('-c', 'user.name=Artifact Test', '-c', 'user.email=test@example.test', '-c', 'commit.gpgsign=false',
        '-c', 'core.hooksPath=/dev/null', 'commit', '-qm', 'Fixture')
    source = { 'kind' => 'git_commit', 'commit' => git('rev-parse', 'HEAD'), 'scope' => ['lib/'] }

    expect(identity.current?(source)).to be true
    File.write(File.join(@project, 'outside.md'), 'Outside the scope')
    expect(identity.current?(source)).to be true
    File.write(path, "value = 43\n")
    expect(identity.current?(source)).to be false
    File.write(path, "value = 42\n")
    git('update-index', '--assume-unchanged', 'lib/source.rb')
    File.write(path, "value = 44\n")
    expect { identity.current?(source) }.to raise_error(ComprehensionWorkflow::ArtifactError, /Git index flags/)
    File.write(path, "value = 42\n")
    git('update-index', '--no-assume-unchanged', 'lib/source.rb')
    File.write(File.join(@project, 'lib/extra.rb'), 'Untracked source')
    expect(identity.current?(source)).to be false
  end

  it 'detects omitted files and a changed snapshot in a directory manifest' do
    FileUtils.mkdir_p(File.join(@project, 'lib'))
    file = 'lib/source.rb'
    snapshot = 'snapshot.rb'
    File.write(File.join(@project, file), "value = 42\n")
    FileUtils.cp(File.join(@project, file), File.join(@project, snapshot))
    sha = Digest::SHA256.file(File.join(@project, file)).hexdigest
    source = {
      'kind' => 'file_manifest', 'scope' => ['lib/'], 'files' => [{ 'path' => file, 'sha256' => sha }],
      'snapshot' => { 'path' => snapshot, 'sha256' => sha, 'restore' => "Copy #{snapshot} to #{file}" }
    }

    expect(identity.current?(source)).to be true
    File.write(File.join(@project, 'lib/extra.rb'), 'Extra source')
    expect(identity.current?(source)).to be false
    File.write(File.join(@project, snapshot), 'Altered snapshot')
    expect { identity.current?(source) }.to raise_error(ComprehensionWorkflow::ArtifactError, /snapshot.*SHA-256/)
  end

  it 'uses the recorded commit tree for membership and requires the pinned HEAD for live checks' do
    git('init', '-q')
    File.write(File.join(@project, 'source.rb'), "value = 42\n")
    git('add', 'source.rb')
    author = ['-c', 'user.name=Fixture', '-c', 'user.email=fixture@example.test', '-c', 'commit.gpgsign=false',
              '-c', 'core.hooksPath=/dev/null']
    git(*author, 'commit', '-qm', 'Candidate')
    source = { 'kind' => 'git_commit', 'commit' => git('rev-parse', 'HEAD'), 'scope' => ['.'] }
    store.synchronize { store.save('slice.json', '{}') }
    expect(identity.current?(source)).to be true

    git(*author, 'commit', '--allow-empty', '-qm', 'Another candidate with the same tree')
    expect(identity.current?(source)).to be false
    git('rm', 'source.rb')
    File.write(File.join(@project, 'new.rb'), 'new file')
    git('add', 'new.rb')
    expect(identity.includes_file?(source, 'source.rb')).to be true
    expect(identity.includes_file?(source, 'new.rb')).to be false
  end
end
