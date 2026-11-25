# frozen_string_literal: true

require 'fileutils'
require 'find'
require 'json'
require 'open3'
require 'rbconfig'
require 'tmpdir'

RSpec.describe 'Local Skill release' do
  def run_release(agent_home)
    executable = File.expand_path('../bin/release', __dir__)
    Open3.capture2e(RbConfig.ruby, executable, '--agent-home', agent_home)
  end

  it 'installs an independent runtime and preserves the previous read-only release on update' do
    Dir.mktmpdir('workflow-release-spec') do |directory|
      home = File.join(directory, 'agent')
      project = File.join(directory, 'target')
      Dir.mkdir(project)
      output, installed = run_release(home)
      expect(installed).to be_success, output
      release = JSON.parse(output)
      expect(release['version']).to eq(File.read(File.expand_path('../VERSION', __dir__)).strip)
      expect(File.stat(File.dirname(release['skill'])).mode & 0o222).to be_zero

      status, success = Open3.capture2e(RbConfig.ruby, release['cli'], '--project', project, '--slice', 'smoke',
                                        'status', chdir: directory)
      expect(success).to be_success, status
      expect(JSON.parse(status)).to include('action' => 'initialize')
      expect(Dir.children(project)).to be_empty

      original = File.stat(release['skill']).ino
      updated, success = run_release(home)
      expect(success).to be_success, updated
      backup = JSON.parse(updated).fetch('backup')
      expect(backup).to start_with(File.join(File.realpath(home), 'comprehension-workflow-backups'))
      expect(File.stat(File.join(backup, 'SKILL.md')).ino).to eq(original)
      expect(File.stat(release['skill']).ino).not_to eq(original)
    ensure
      # Temporary directory cleanup needs write access to sealed package directories.
      Find.find(directory) { |path| File.chmod(0o700, path) if File.directory?(path) }
    end
  end

  it 'preserves a directory from an unrelated installation' do
    Dir.mktmpdir('workflow-release-conflict') do |home|
      destination = File.join(home, 'skills/comprehension-workflow')
      FileUtils.mkdir_p(destination)
      marker = File.join(destination, 'SKILL.md')
      File.write(marker, 'Existing content')

      output, status = run_release(home)
      expect(status).not_to be_success
      expect(output).to include('Refusing to replace an unrecognized installation')
      expect(File.read(marker)).to eq('Existing content')
    end
  end
end
