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
  let(:walkthrough_package) { File.join(source, described_class::WALKTHROUGH_DIRECTORY) }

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

  it 'ships a standalone Walkthrough Skill with portable instructions and the shared quality standard' do
    expect(described_class.new(source).publish(check: true, walkthrough: true)).to eq(walkthrough_package)
    files = files_at(walkthrough_package)
    expect(files.keys.grep(%r{(?:\A|/)SKILL\.md\z})).to eq(['SKILL.md'])
    expect(files.fetch('SKILL.md')).to include('name: comprehension-walkthrough')
    expect(files.fetch('SKILL.md')).not_to include('internal:')
    expect(files).to include(described_class::POLICY_LAUNCHER, 'references/personal-comprehension-policy.md')
    expect(files).not_to have_key(described_class::LAUNCHER)
    files.each do |path, contents|
      next unless path.end_with?('.md')

      contents.scan(%r{\]\((?![a-z]+:|/|#)([^\s)#]+)(?:#[^)]*)?\)}i).each do |link|
        target = File.expand_path(link.first, File.dirname(File.join(walkthrough_package, path)))
        expect(target).to start_with("#{walkthrough_package}/")
        expect(File).to be_file(target)
      end
    end
    standard = 'references/walkthrough-standard.md'
    copied_standard = File.join(package, 'references/comprehension-walkthrough', standard)
    expect(files.fetch(standard)).to eq(File.binread(copied_standard))
    expect(File.read(File.join(package, described_class::GUIDE))).to include('comprehension-walkthrough/phase.md')
  end

  it 'publishes all six targets and a source-grounded, read-only explanation procedure' do
    entry = File.read(File.join(walkthrough_package, 'SKILL.md'))
    targets = File.read(File.join(walkthrough_package, 'references/source-targets.md'))
    standard = File.read(File.join(walkthrough_package, 'references/walkthrough-standard.md'))

    expect(entry).to include('without a slice, approval, verification report, or focus selection',
                             'read-only by default', 'End naturally without a comprehension sign-off',
                             'explicit approval of the exact edit',
                             'existing Refine and Independent Re-verification procedure')
    expect(targets.scan(/^## (.*)$/).flatten).to eq(
      ['File', 'Method or function', 'Selected code', 'Git commit', 'Git diff', 'Implementation Slice']
    )
    expect(targets).to include('Read exact revised or parent source', 'Preserve direction, baseline, and path scope',
                               'Bind verification claims to the checked attempt and Source Identity')
    expect(standard).to include('class or component skeleton with real source signatures', '**Method contracts.**',
                                '**Data shapes.**', '**State transitions.**', 'side effects',
                                'Summarize simple delegation', 'Label a worked example as illustrative',
                                'next to the relevant source lines', 'documented intent, and what you infer')
    expect(standard).to include('Knowledge gap', 'Expression barrier', 'Data shape barrier',
                                'Business contract barrier', 'Design barrier', 'Behavioral conformance concern')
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

  it 'loads personal preferences from the active authoring instructions within the approval boundaries' do
    files = files_at(package)
    workflow = File.dirname(described_class::GUIDE)
    design = files.fetch('references/comprehension-design/phase.md')
    implementation = files.fetch(described_class::GUIDE).split(/^## Implementation$/).last.split(/^## /).first
    guide = files.fetch("#{workflow}/personal-comprehension-policy.md")

    expect(design).to include('run `personal-policy design`', 'Apply any returned preferences to the draft')
    expect(implementation).to include('run `personal-policy implementation [LANGUAGE ...]`',
                                      'Apply the returned preferences while writing or repairing code',
                                      'a descriptive name and direct expression can be sufficient')
    expect(guide).to include('Preserve the higher-priority requirement',
                             'Tell the developer which preference conflicts',
                             'keep that interface even if the personal policy prefers a nullable fee')
    %w[requirements test-preparation verification].each do |phase|
      expect(files.fetch("references/comprehension-#{phase}/phase.md")).not_to include('personal-policy')
    end
  end

  it 'requires prepared Acceptance Tests and small-batch Unit Tests in one test-first cycle' do
    workflow = File.read(File.join(package, described_class::GUIDE))
    preparation = File.read(File.join(package, 'references/comprehension-test-preparation/phase.md'))

    expect(preparation).to include('before implementing the corresponding behavior', 'Behavioral Requirement IDs')
    expect(workflow).to include('TDD is mandatory for both levels', 'two required test levels',
                                'Reuse the prepared Acceptance Tests', 'Add an Acceptance Test only for a genuine gap',
                                'write a small batch of Unit Tests before changing production behavior',
                                'rerun the same Unit Tests, then rerun the selected Acceptance Tests')
  end

  it 'distinguishes real RED from setup failure and records already-green and inapplicable cases' do
    workflow = File.read(File.join(package, described_class::GUIDE))

    expect(workflow).to include('already GREEN before implementation', 'Fix the test environment before proceeding',
                                'expected behavior was missing or wrong', 'Unit Testing Assessment',
                                'record Not Applicable with what changed', 'checks still needed')
  end

  it 'has the independent verifier check both test levels, actual TDD evidence and candidate identity' do
    verification = File.read(File.join(package, 'references/comprehension-verification/phase.md'))

    expect(verification).to include('prepared executable Acceptance Tests', 'Unit Testing Assessment',
                                    'source-bound RED and GREEN outputs', 'setup failure supplies no RED evidence',
                                    'code and tests in the same Source Identity', 'verification_gap')
  end

  it 'delivers verified source for review, refinement, or finish and makes walkthroughs optional' do
    entry = File.read(File.join(package, 'SKILL.md'))
    workflow = File.read(File.join(package, described_class::GUIDE))

    expect(entry).to include('when the developer chooses Finish', 'only when the developer requests')
    expect(workflow).to include('Link the actual source or diff', '**Review / Explain**', '**Refine**', '**Finish**',
                                'Keep the current branch and worktree', 'same independent verification',
                                'add relevant characterization or regression tests before edits',
                                'A walkthrough, Focus selection, and comprehension sign-off are optional')
  end

  it 'uses the same explicitly accepted policy edit after Design Approval and verified refinement' do
    workflow = File.read(File.join(package, described_class::GUIDE))
    design = File.read(File.join(package, 'references/comprehension-design-review/phase.md'))
    policy_path = File.join(package, File.dirname(described_class::GUIDE), 'personal-comprehension-policy.md')
    guide = File.read(policy_path)

    expect(workflow).to include('propose a reusable policy improvement',
                                'personal-comprehension-policy.md#grow-a-personal-policy')
    expect(design).to include('personal-comprehension-policy.md#grow-a-personal-policy', 'regardless of the proposal')
    expect(guide).to include('**Accept**, **Edit / Clarify**, or **Decline**', 'After explicit acceptance',
                             'verification requirements, and project rules authoritative')
  end

  it 'uses recorded Design Review feedback at the non-blocking approval handoff, including on resume' do
    review = File.read(File.join(package, 'references/comprehension-design-review/phase.md'))
    workflow = File.read(File.join(package, described_class::GUIDE))

    expect(review).to include('## After Design Approval', 'Follow `supersedes`', 'saved `clarifications/`',
                              'sender-level FIFO changes the business contract', 'Skip the proposal',
                              'separate approval of the exact policy edit', 'source feedback, proposed rule and reason')
    expect(workflow).to include('`requirement_extraction / extract`', 'phase.md#after-design-approval',
                                'for a handoff that has yet to be handled')
  end

  it 'applies Design preferences before drafting while preserving the mandatory design information' do
    design = File.read(File.join(package, 'references/comprehension-design/phase.md'))

    expect(design).to include('Before drafting or revising, run `personal-policy design`',
                              'Continue with the Design Standard when no policy applies',
                              'Keep important fields and types, method contracts, business outcomes',
                              'critical invariants, consequential decisions, and material assumptions',
                              'keep the required information and explain the conflict')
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
    root = global ? home : project
    verify_installed_payload(root, project, directory, copy:)
    verify_installed_walkthrough(root, project, directory)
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

  def verify_installed_walkthrough(root, project, directory)
    walkthrough = File.join(root, '.agents/skills', described_class::WALKTHROUGH_NAME)
    expect(files_at(File.realpath(walkthrough))).to eq(files_at(walkthrough_package))
    verify_standalone_policy(walkthrough, project, directory)
  end

  def verify_standalone_policy(walkthrough, project, directory)
    launcher = File.join(walkthrough, described_class::POLICY_LAUNCHER)
    output, status = Open3.capture2e({ 'CW_PERSONAL_POLICY_DIR' => nil }, RbConfig.ruby, launcher,
                                     '--project', project, 'walkthrough', chdir: directory)
    expect(status).to be_success, output
    expect(JSON.parse(output)).to eq([])
  end

  it 'discovers and installs the package via Skills CLI in both scopes and modes' do
    skip 'Set CW_SKILLS_CLI_TEST=1 to run the Skills CLI integration test' unless ENV['CW_SKILLS_CLI_TEST'] == '1'

    Dir.mktmpdir('cw-skills-cli') do |directory|
      env = isolated_environment(File.join(directory, 'discovery'))
      project = FileUtils.mkdir_p(File.join(directory, 'discovery/project')).first
      output = skills(env, project, '--list').gsub(/\e\[[\d;]*m/, '')
      expect(output).to match(/Found 2 skills\b/)
      skills(env, project, '--skill', described_class::WALKTHROUGH_NAME, '--agent', 'codex', '--yes')
      root = File.join(project, '.agents/skills')
      expect(File).not_to exist(File.join(root, described_class::NAME))
      verify_standalone_policy(File.join(root, described_class::WALKTHROUGH_NAME), project, directory)
      [false, true].repeated_permutation(2).each do |global, copy|
        verify_install(File.join(directory, "#{global}-#{copy}"), global:, copy:)
      end
    end
  end
end
