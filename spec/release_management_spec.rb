# frozen_string_literal: true

require 'fileutils'
require 'tmpdir'
require_relative '../scripts/release_management'

RSpec.describe ComprehensionWorkflow::ReleaseManagement do
  let(:version) { '9.0.0' }
  let(:baseline) { '8.4.2' }
  let(:tag) { "v#{version}" }
  let(:tag_ref) { "refs/tags/#{tag}" }
  let(:github) { 'example/workflow-fixture' }
  let(:url) { "https://github.com/#{github}/releases/tag/#{tag}" }
  let(:notes) { "- A test-only change.\n\n### Compatibility\n\n- No fixture migration." }
  let(:package) { ComprehensionWorkflow::SkillPackage::DIRECTORY }
  let(:commands) { ComprehensionWorkflow::ReleaseCommands.new(@root) }
  let(:release) { described_class.new(@root) }

  around do |example|
    Dir.mktmpdir('cw-release-management-spec') do |directory|
      @root = File.join(directory, 'checkout')
      @notes_file = File.join(directory, 'release-notes.md')
      FileUtils.mkdir_p(@root)
      example.run
    end
  end

  before do
    prepare_repository
    @pushes = []
    @release_creations = []
    @installation_attempts = 0
    allow(ComprehensionWorkflow::ReleaseCommands).to receive(:new).with(@root).and_return(commands)
    allow(commands).to receive(:run).and_wrap_original do |original, *args, **options|
      run_in_fixture(original, args, options)
    end
  end

  def prepare_repository
    source = File.realpath('..', __dir__)
    inputs = %w[bin lib scripts skill templates].map { |path| File.join(source, path) }
    FileUtils.cp_r(inputs, @root)
    File.write(File.join(@root, 'VERSION'), "#{baseline}\n")
    File.write(File.join(@root, 'CHANGELOG.md'), "# Changelog\n\n## #{baseline}\n\n- Original fixture.\n")
    File.write(@notes_file, "#{notes}\n")
    git('init', '--initial-branch=main')
    git('config', 'user.name', 'Release Fixture')
    git('config', 'user.email', 'release@example.test')
    git('config', 'commit.gpgSign', 'false')
    git('config', 'tag.gpgSign', 'false')
    git('config', 'core.hooksPath', File::NULL)
    git('remote', 'add', 'origin', "https://github.com/#{github}.git")
    commands.run(RbConfig.ruby, 'bin/release', '--build')
    git('add', '--all')
    git('commit', '-m', 'Set up release fixture')
    @remote_commit = git('rev-parse', 'HEAD').strip
  end

  def git(...) = commands.git(...)

  def run_in_fixture(original, args, options)
    case args.first(2)
    when %w[git ls-remote] then mock_remote_refs
    when %w[git push] then mock_push(args)
    when %w[gh api] then JSON.generate([[@github_release].compact])
    when %w[gh release] then mock_create_release(args)
    when %w[npx --yes] then mock_install(args, options)
    when %w[bundle exec]
      raise ArgumentError, 'fixture validation failed' if @fail_checks

      ''
    else original.call(*args, **options)
    end
  end

  def mock_remote_refs
    result = "ref: refs/heads/main\tHEAD\n#{@remote_commit}\tHEAD\n#{@remote_commit}\trefs/heads/main\n"
    return result unless @remote_tag

    "#{result}#{@remote_tag}\t#{tag_ref}\n#{@remote_target}\t#{tag_ref}^{}\n"
  end

  def mock_push(args)
    expect(args[2..4]).to eq(%w[--atomic --no-follow-tags origin])
    raise ArgumentError, 'fixture push denied' if @fail_push

    @pushes << args
    @remote_commit = args.fetch(5).delete_suffix(':refs/heads/main')
    @remote_tag = args.fetch(6).delete_suffix(":#{tag_ref}")
    @remote_target = git('rev-parse', "#{@remote_tag}^{}").strip
    ''
  end

  def mock_create_release(args)
    expect(args.take(5)).to eq(['gh', 'release', 'create', tag, '--repo'])
    expect(args).to include("github.com/#{github}", '--verify-tag')
    @release_creations << File.read(args.fetch(args.index('--notes-file') + 1))
    raise ArgumentError, 'fixture release creation failed' if @fail_release

    @github_release = {
      'tag_name' => tag, 'name' => tag, 'draft' => false, 'prerelease' => false,
      'body' => @release_creations.last, 'html_url' => url
    }
    ''
  end

  def mock_install(args, options)
    expect(args).to include("#{github}@#{tag}", 'codex', '--skill', 'cw')
    @installation_attempts += 1
    raise ArgumentError, 'fixture install verification failed' if @fail_install

    destination = File.join(options.fetch(:directory), '.agents/skills')
    FileUtils.mkdir_p(destination)
    FileUtils.cp_r(File.join(@root, package), destination)
    ''
  end

  def prepare = release.prepare(version, notes: @notes_file)
  def publish = release.publish(version, remote: 'origin', repo: github)

  def commit_prepared_release
    prepare
    git('add', '--', 'VERSION', 'CHANGELOG.md', package)
    git('commit', '-m', "Release fixture #{tag}")
  end

  it 'prepares, builds and validates a version without committing, tagging, or publishing' do
    original = git('rev-parse', 'HEAD')
    expect(prepare).to include("Prepared #{tag}")
    expect(release.prepare(version)).to include("Prepared #{tag}")
    expect(File.read(File.join(@root, 'VERSION'))).to eq("#{version}\n")
    changelog = File.read(File.join(@root, 'CHANGELOG.md'))
    expect(changelog.scan("## #{version}").size).to eq(1)
    expect(changelog).to include(notes, "## #{baseline}")
    expect(File.read(File.join(@root, package, 'runtime/VERSION'))).to eq("#{version}\n")
    expect(commands.run(RbConfig.ruby, 'bin/release', '--check')).to include(package)
    expect(git('rev-parse', 'HEAD')).to eq(original)
    expect(git('tag', '--list')).to be_empty
    expect(@pushes).to be_empty
    expect(@release_creations).to be_empty
  end

  it 'requires a newer stable version and reviewed notes' do
    expect { release.prepare('v9.0.0') }.to raise_error(ArgumentError, /stable SemVer/)
    expect { release.prepare('8.4.1') }.to raise_error(ArgumentError, /newer/)
    expect { release.prepare(version) }.to raise_error(ArgumentError, /release notes/)
    expect(git('status', '--porcelain')).to be_empty
  end

  it 'promotes committed Unreleased notes and rejects an inconsistent retry' do
    changelog = File.join(@root, 'CHANGELOG.md')
    File.write(changelog, File.read(changelog).sub("## #{baseline}", "## Unreleased\n\n#{notes}\n\n## #{baseline}"))
    git('add', 'CHANGELOG.md')
    git('commit', '-m', 'Review fixture notes')
    release.prepare(version)
    expect(File.read(changelog)).not_to include('## Unreleased')
    expect(File.read(changelog)).to include("## #{version}\n\n#{notes}")
    File.write(@notes_file, '- Conflicting notes.')
    expect { prepare }.to raise_error(ArgumentError, /notes differ/)
  end

  it 'stops on failed preparation validation and can resume the same release' do
    @fail_checks = true
    expect { prepare }.to raise_error(ArgumentError, /validation failed/)
    expect(git('tag', '--list')).to be_empty
    @fail_checks = false
    expect(prepare).to include("Prepared #{tag}")
  end

  it 'publishes and verifies exactly once while allowing safe retries' do
    commit_prepared_release
    expect(publish).to eq(url)
    expect(publish).to eq(url)
    expect(@pushes.size).to eq(1)
    expect(@release_creations).to eq(["#{notes}\n"])
    expect(@installation_attempts).to eq(2)
    expect(git('cat-file', '-t', tag).strip).to eq('tag')
    expect(git('rev-parse', 'HEAD').strip).to eq(@remote_target)
  end

  it 'resumes after tag push or release creation without republishing existing objects' do
    commit_prepared_release
    @fail_push = true
    expect { publish }.to raise_error(ArgumentError, /push denied/)
    object = git('rev-parse', tag)
    @fail_push = false
    @fail_release = true
    expect { publish }.to raise_error(ArgumentError, /creation failed/)
    @fail_release = false
    @fail_install = true
    expect { publish }.to raise_error(ArgumentError, /verification failed/)
    @fail_install = false
    expect(publish).to eq(url)
    expect(git('rev-parse', tag)).to eq(object)
    expect(@pushes.size).to eq(1)
    expect(@release_creations.size).to eq(2)
  end

  it 'refuses dirty preparation and publication, the wrong destination, and failed checks' do
    unrelated = File.join(@root, 'local-only')
    File.write(unrelated, 'preserve this')
    expect { prepare }.to raise_error(ArgumentError, /clean tree/)
    expect(File.read(unrelated)).to eq('preserve this')
    File.unlink(unrelated)
    commit_prepared_release
    File.write(unrelated, 'preserve again')
    expect { publish }.to raise_error(ArgumentError, /clean working tree/)
    File.unlink(unrelated)
    expect { release.publish(version, remote: 'origin', repo: 'different/repo') }
      .to raise_error(ArgumentError, /Fetch and push/)
    git('switch', '-c', 'topic')
    expect { publish }.to raise_error(ArgumentError, /default branch/)
    git('switch', 'main')
    @fail_checks = true
    expect { publish }.to raise_error(ArgumentError, /validation failed/)
    expect(git('tag', '--list')).to be_empty
    expect(@pushes).to be_empty
  end

  it 'protects conflicting local and remote tags and existing GitHub releases' do
    commit_prepared_release
    @remote_tag = 'other-object'
    @remote_target = @remote_commit
    expect { publish }.to raise_error(ArgumentError, /Existing remote tag/)
    @remote_tag = nil
    @github_release = { 'tag_name' => tag, 'draft' => true }
    expect { publish }.to raise_error(ArgumentError, /conflicts/)
    @github_release = nil
    git('tag', tag, 'HEAD^')
    expect { prepare }.to raise_error(ArgumentError, /already exists/)
    expect { publish }.to raise_error(ArgumentError, /Existing local tag/)
    expect(git('cat-file', '-t', tag).strip).to eq('commit')
    expect(@pushes).to be_empty
    expect(@release_creations).to be_empty
  end

  it 'rejects a committed package that diverges from the verified build' do
    prepare
    File.write(File.join(@root, package, 'runtime/VERSION'), "#{baseline}\n")
    git('add', '--', 'VERSION', 'CHANGELOG.md', package)
    git('commit', '-m', 'Commit a stale package fixture')
    expect { publish }.to raise_error(ArgumentError, /Skill package is out of date/)
    expect(@pushes).to be_empty
    expect(git('tag', '--list')).to be_empty
  end

  it 'publishes and verifies when version, changelog, and source changes share a commit' do
    File.write(File.join(@root, 'fixture-source'), 'bundled with release')
    File.write(File.join(@root, 'VERSION'), "#{version}\n")
    changelog = File.join(@root, 'CHANGELOG.md')
    File.write(changelog, "# Changelog\n\n## #{version}\n\n#{notes}\n\n## #{baseline}\n\n- Original fixture.\n")
    commands.run(RbConfig.ruby, 'bin/release', '--build')
    git('add', '--all')
    git('commit', '-m', 'Bundle source and release updates')
    @remote_commit = git('rev-parse', 'HEAD').strip

    expect(release.prepare(version)).to include("Prepared #{tag}")
    expect(publish).to eq(url)
  end

  it 'refuses to push source commits that have not landed on the default branch' do
    File.write(File.join(@root, 'fixture-source'), 'not on the remote')
    git('add', 'fixture-source')
    git('commit', '-m', 'Unpublished fixture change')
    commit_prepared_release
    expect { publish }.to raise_error(ArgumentError, /Land the source changes/)
    expect(@pushes).to be_empty
    expect(git('tag', '--list')).to be_empty
  end
end
