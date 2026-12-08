# frozen_string_literal: true

require 'fileutils'
require 'find'
require 'json'
require 'open3'
require 'rbconfig'
require 'tmpdir'

RSpec.describe 'Local Skill release' do
  let(:version) { File.read(File.expand_path('../VERSION', __dir__)).strip }

  def run_release(agent_home)
    executable = File.expand_path('../bin/release', __dir__)
    Open3.capture2e(RbConfig.ruby, executable, '--agent-home', agent_home)
  end

  it 'reports the checkout version without a project or a slice' do
    cli = File.expand_path('../bin/comprehension-artifacts', __dir__)
    Dir.mktmpdir('workflow-version-spec') do |directory|
      %w[version --version].each do |argument|
        output, status = Open3.capture2e(RbConfig.ruby, cli, argument, chdir: directory)
        expect(status).to be_success, output
        expect(output.strip).to eq(version)
      end
      expect(Dir.children(directory)).to be_empty
    end
  end

  it 'installs an independent runtime and preserves the previous read-only release on update' do
    Dir.mktmpdir('workflow-release-spec') do |directory|
      home = File.join(directory, 'agent')
      project = File.join(directory, 'target')
      Dir.mkdir(project)
      output, installed = run_release(home)
      expect(installed).to be_success, output
      release = JSON.parse(output)
      expect(release['version']).to eq(version)
      expect(File.stat(File.dirname(release['skill'])).mode & 0o222).to be_zero

      package = File.dirname(release.fetch('skill'))
      %w[
        config/comprehension-policy.yml
        lib/comprehension_workflow/completion_review_state.rb
        lib/comprehension_workflow/personal_policy_command.rb
        lib/comprehension_workflow/review_server.rb
        lib/comprehension_workflow/workflow_status.rb
      ].each do |relative|
        source_path = File.expand_path("../#{relative}", __dir__)
        expect(File.binread(File.join(package, 'runtime', relative))).to eq(File.binread(source_path))
      end

      guide = 'references/comprehension-workflow/references/implementation-workflow.md'
      expect(File.read(File.join(package, guide))).to include('When the developer requests the existing walkthrough',
                                                              'serve-completion-review VERSION SHA --open',
                                                              'Resume Comprehension Workflow')

      %w[version --version].each do |argument|
        output, success = Open3.capture2e(RbConfig.ruby, release['cli'], argument, chdir: directory)
        expect(success).to be_success, output
        expect(output.strip).to eq(version)
      end

      status, success = Open3.capture2e(RbConfig.ruby, release['cli'], '--project', project, '--slice', 'smoke',
                                        'status', chdir: directory)
      expect(success).to be_success, status
      expect(JSON.parse(status)).to include('action' => 'initialize')

      policy_library = File.join(package, 'runtime/lib/comprehension_workflow/policy')
      action = 'puts ComprehensionWorkflow::Policy.load.dig("categories", "business_logic", "level")'
      level, loaded = Open3.capture2e(RbConfig.ruby, '-r', policy_library, '-e', action, chdir: project)
      expect(loaded).to be_success, level
      expect(level.strip).to eq('walkthrough')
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

  it 'loads the documented project override from the installed release' do
    Dir.mktmpdir('workflow-project-policy') do |directory|
      configured, status = run_release(File.join(directory, 'agent'))
      expect(status).to be_success, configured
      installation = File.dirname(JSON.parse(configured).fetch('skill'))
      library = File.join(installation, 'runtime/lib')
      guide = File.join(installation, 'references/comprehension-workflow/references',
                        'implementation-workflow.md')
      yaml = File.read(guide).lines.drop_while { |line| line.strip != '## Project Policy' }
      yaml = yaml.drop_while { |line| line.strip != '```yaml' }.drop(1).take_while { |line| line.strip != '```' }
      expect(yaml).not_to be_empty
      project = File.join(directory, 'target')
      config = File.join(project, '.comprehension-workflow/comprehension-policy.yml')
      FileUtils.mkdir_p(File.dirname(config))
      File.write(config, yaml.join)

      action = <<~RUBY
        policy = ComprehensionWorkflow::Policy.load_for_project(ARGV.fetch(0))
        puts policy.dig('examples', 'rails_model_validation', 'level')
      RUBY
      level, loaded = Open3.capture2e(RbConfig.ruby, '-I', library, '-r', 'comprehension_workflow/policy', '-e',
                                      action, project, chdir: directory)
      expect(loaded).to be_success, level
      expect(level.strip).to eq('walkthrough')
    ensure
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

  it 'recognizes a legacy 0.3.0 install and leaves it in place' do
    Dir.mktmpdir('workflow-legacy-release') do |home|
      destination = File.join(home, 'skills/comprehension-workflow')
      FileUtils.mkdir_p(File.join(destination, '.release/bin'))
      manifest = JSON.generate('skill' => 'comprehension-workflow', 'version' => '0.3.0',
                               'development_source' => '/old/workflow-checkout')
      File.write(File.join(destination, 'RELEASE.json'), manifest)
      File.write(File.join(destination, 'SKILL.md'), 'Legacy entry')

      output, status = run_release(home)
      expect(status).not_to be_success
      expect(output).to include('Legacy installation', 'README migration steps')
      expect(File.read(File.join(destination, 'RELEASE.json'))).to eq(manifest)
      expect(File.read(File.join(destination, 'SKILL.md'))).to eq('Legacy entry')
      expect(Dir.children(home)).to match_array(%w[skills .comprehension-workflow-release.lock])
    end
  end
end
