# frozen_string_literal: true

require 'fileutils'
require 'json'
require 'open3'
require 'rbconfig'
require 'tmpdir'
require_relative '../scripts/skill_package'

RSpec.describe ComprehensionWorkflow::SkillPackage do
  let(:source) { File.realpath('..', __dir__) }
  let(:package) { File.join(source, described_class::DIRECTORY) }

  def files_at(root)
    Dir.glob('**/*', File::FNM_DOTMATCH, base: root).filter_map do |path|
      file = File.join(root, path)
      expect(File).not_to be_symlink(file)
      [path, File.binread(file)] if File.file?(file)
    end.to_h
  end

  def check_status(cli, project, cwd)
    output, status = Open3.capture2e(RbConfig.ruby, cli, '--project', project, '--slice', 'packaging-smoke',
                                     'status', chdir: cwd)
    expect(status).to be_success, output
    expect(JSON.parse(output)).to include('action' => 'initialize')
  end

  def check_implementation_guidance(skill)
    entry = File.read(File.join(skill, 'SKILL.md'))
    guide_path = entry[/\[workflow guide\]\(([^)]+)\)/, 1]
    guide = File.read(File.join(skill, guide_path))
    phase_link = guide[/^\| Implementation \| \[[^\]]+\]\(#([^)]+)\)/, 1]
    implementation = guide.split(/^## /).find { |section| section.lines.first.chomp.downcase == phase_link }
    expect(implementation).not_to be_nil

    cycle = implementation.split(/^### /).find { |section| section.start_with?("Test-driven development\n") }
    expect(cycle).not_to be_nil, 'The Implementation phase must include the test-driven development cycle'
    expect(cycle.scan(/^\d+\. \*\*(RED|GREEN|REFACTOR)\./).flatten).to eq(%w[RED GREEN REFACTOR])
  end

  it 'ships exactly the generated package and resolves instructions within it' do
    expect(described_class.new(source).publish(check: true)).to eq(package)
    files = files_at(package)
    expect(files.keys.grep(%r{(?:\A|/)SKILL\.md\z})).to eq(['SKILL.md'])
    expect(files.fetch('SKILL.md')).not_to include('internal:')
    expect(files).to include('assets/artifact-contract.md', 'assets/design-draft.md',
                             'runtime/config/comprehension-policy.yml',
                             'runtime/config/comprehension-policy-examples.yml')
    files.each do |path, contents|
      expect(contents).not_to include(source)
      next unless path.end_with?('.md')

      contents.scan(%r{\]\((?![a-z]+:|/|#)([^\s)#]+)(?:#[^)]*)?\)}i).each do |link|
        target = File.expand_path(link.first, File.dirname(File.join(package, path)))
        expect(target).to start_with("#{package}/")
        expect(File).to be_file(target)
      end
    end
  end

  it 'exposes the Implementation cycle and runs read-only status after the Skill moves' do
    Dir.mktmpdir('cw-portable-skill') do |directory|
      project = FileUtils.mkdir_p(File.join(directory, 'target project')).first
      original = File.join(directory, 'original')
      FileUtils.cp_r(package, original)
      moved = File.join(directory, 'moved skill')
      File.rename(original, moved)
      check_implementation_guidance(moved)
      moved_cli = File.join(moved, described_class::LAUNCHER)
      check_status(moved_cli, project, directory)

      cli = File.join(directory, 'launcher')
      File.symlink(moved_cli, cli)
      check_status(cli, project, directory)
      expect(Dir.children(project)).to be_empty
    end
  end

  it 'ships the pseudocode specification and links to it from each authoring entry' do
    files = files_at(package)
    reference = 'behavioral-pseudocode-specification.md'
    design = 'references/comprehension-design'

    expect(files).to have_key("#{design}/references/#{reference}")
    expect(files.fetch("#{design}/phase.md")).to include("](references/#{reference})")
    expect(files.fetch("#{design}/references/design-standard.md")).to include("](#{reference})")
    expect(files.fetch('assets/design-draft.md')).to include("](../#{design}/references/#{reference})")
  end

  it 'ships the draft annotation markers and the Design Review revision contract' do
    files = files_at(package)
    draft = files.fetch('assets/design-draft.md').dup.force_encoding(Encoding::UTF_8)
    guidance = files.fetch('references/comprehension-design/phase.md')
    gate = files.fetch('references/comprehension-design-review/references/human-decision-gate.md')

    expect(draft.scan(/^### ([A-Z-]+-001) ·/).flatten).to eq(
      %w[CONCEPT-001 RESPONSIBILITY-001 DATA-STRUCTURE-001 DATA-FLOW-001 RATIONALE-001]
    )
    expect(guidance).to include('Incorporate each clarification into the new Markdown draft',
                                'new review and Focus Basis')
    expect(gate.scan(/^- \*\*([^*]+)\*\*/).flatten).to eq(['Approve Design', 'Submit Feedback', 'Reject with Reason'])
  end

  def skills(env, project, *args)
    output, status = Open3.capture2e(env, 'npx', '--yes', 'skills@1.9.1', 'add', source, *args, chdir: project)
    expect(status).to be_success, output
    output
  end

  def isolated_environment(directory)
    {
      'HOME' => File.join(directory, 'home'),
      'XDG_CONFIG_HOME' => File.join(directory, 'config'),
      'XDG_STATE_HOME' => File.join(directory, 'state'),
      'XDG_DATA_HOME' => File.join(directory, 'data'),
      'CLAUDE_CONFIG_DIR' => nil,
      'CODEX_HOME' => nil,
      'INSTALL_INTERNAL_SKILLS' => nil,
      'npm_config_cache' => File.join(File.dirname(directory), 'npm'),
      'DISABLE_TELEMETRY' => '1'
    }
  end

  def existing_skill(root, name)
    path = File.join(root, '.agents', 'skills', name, 'SKILL.md')
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, 'Existing Skill')
    path
  end

  def verify_install(directory, global:, copy:)
    env = isolated_environment(directory)
    home = env.fetch('HOME')
    project = File.join(directory, 'project')
    other_skills = [existing_skill(home, 'other-skill'), existing_skill(project, 'other-skill')]
    # A project install can coexist with a preserved legacy user installation.
    other_skills << existing_skill(home, 'comprehension-workflow') unless global
    flags = []
    flags << '--global' if global
    flags << '--copy' if copy
    skills(env, project, '--yes', '--agent', 'codex', '--agent', 'claude-code',
           '--agent', 'opencode', '--agent', 'cursor', '--agent', 'gemini-cli', *flags)
    verify_installed_payload(global ? home : project, project, directory, copy:)
    other_skills.each { |path| expect(File.read(path)).to eq('Existing Skill') }
    expect(File).not_to be_exist(File.join(project, '.comprehension-workflow'))
  end

  def verify_installed_payload(root, project, directory, copy:)
    canonical = File.join(root, '.agents/skills/comprehension-workflow')
    claude = File.join(root, '.claude/skills/comprehension-workflow')
    expect(File.symlink?(claude)).to eq(!copy)
    expect(File.realpath(claude)).to eq(File.realpath(canonical)) unless copy
    [canonical, claude].each do |skill|
      expect(files_at(File.realpath(skill))).to eq(files_at(package))
      check_status(File.join(skill, described_class::LAUNCHER), project, directory)
    end
    moved = File.join(directory, 'relocated skill')
    File.rename(canonical, moved)
    check_status(File.join(moved, described_class::LAUNCHER), project, directory)
  end

  it 'discovers and installs the package via Skills CLI in both scopes and modes' do
    skip 'Set CW_SKILLS_CLI_TEST=1 to run the Skills CLI integration test' unless ENV['CW_SKILLS_CLI_TEST'] == '1'

    Dir.mktmpdir('cw-skills-cli') do |directory|
      env = isolated_environment(File.join(directory, 'discovery'))
      project = FileUtils.mkdir_p(File.join(directory, 'discovery/project')).first
      output = skills(env, project, '--list').gsub(/\e\[[\d;]*m/, '')
      expect(output).to match(/Found 1 skill\b/)
      [false, true].repeated_permutation(2).each do |global, copy|
        verify_install(File.join(directory, "#{global}-#{copy}"), global:, copy:)
      end
    end
  end
end
