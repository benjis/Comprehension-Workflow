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
  let(:workflow_guide) { 'references/implementation-workflow.md' }

  def files_at(root)
    Dir.glob('**/*', File::FNM_DOTMATCH, base: root).filter_map do |path|
      file = File.join(root, path)
      expect(File).not_to be_symlink(file)
      [path, File.binread(file)] if File.file?(file)
    end.to_h
  end

  def installed_command(cli, project, *args, env: {}, input: nil)
    output, status = Open3.capture2e(env, RbConfig.ruby, cli, '--project', project, *args,
                                     chdir: File.dirname(project), stdin_data: input.to_s)
    expect(status).to be_success, output
    JSON.parse(output)
  end

  def check_status(cli, project)
    default = installed_command(cli, project, 'interact')
    expect(default).to include('current' => 'Not Started')
    expect(default).to eq(installed_command(cli, project, 'interact', 'status'))
  end

  def check_implementation_guidance(skill)
    entry = File.read(File.join(skill, 'SKILL.md'))
    guide_path = entry[/\[workflow guide\]\(([^)]+)\)/, 1]
    guide = File.read(File.join(skill, guide_path))
    impl_link = guide[/^\| Implementation \| \[[^\]]+\]\(([^)]+)\)/, 1]
    implementation = File.read(File.join(skill, File.dirname(guide_path), impl_link))

    cycle = implementation.split(/^## /).find { |section| section.start_with?("Test-driven development\n") }
    expect(cycle).not_to be_nil, 'The Implementation phase must include the test-driven development cycle'
    expect(cycle.scan(/^\d+\. \*\*(RED|GREEN|REFACTOR)\.\*\*/).flatten).to eq(%w[RED GREEN REFACTOR])
  end

  it 'ships exactly the generated package and resolves instructions within it' do
    expect(described_class.new(source).publish(check: true)).to eq(package)
    files = files_at(package)
    expect(files.keys.grep(%r{(?:\A|/)SKILL\.md\z})).to eq(['SKILL.md'])
    expect(files.fetch('SKILL.md')).to include("name: cw\n", 'With no subcommand or other request, show status',
                                               described_class::LAUNCHER, 'interact [COMMAND [ARGS]]', 'next_guides')
    expect(Dir.children(File.join(source, 'skills'))).to eq(['cw'])
    expect(files).to include('assets/artifact-contract.md', 'assets/design-draft.md',
                             'references/design/design.md', 'references/design/standard.md',
                             'references/design/review.md', 'references/walkthrough/walkthrough.md',
                             'references/implementation/verification.md',
                             'references/personal-comprehension-policy.md')
    obsolete = /(?:focus|completion-review|comprehension-artifacts-core|legacy_web_review|implementation_escalation|
                   implementation_discoveries)/x
    expect(files.keys.grep(obsolete)).to be_empty
    interaction = files.fetch("#{File.dirname(workflow_guide)}/interaction.md")
    expect(interaction).to include(described_class::LAUNCHER, 'interact [COMMAND]', 'flowchart TD',
                                   'Personal Policy Learning (optional)', 'Walkthrough / Explain (optional)',
                                   'walkthrough -.->|Return to review| verified_review',
                                   'verified_review -->|Finish| complete')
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

  it 'publishes all six targets and a chat-first debugger walkthrough standard' do
    entry = File.read(File.join(package, 'references/walkthrough/walkthrough.md'))
    targets = File.read(File.join(package, 'references/walkthrough/source-targets.md'))
    standard = File.read(File.join(package, 'references/walkthrough/standard.md'))

    expect(entry).to include('Begin with the source the developer requested', 'read-only by default',
                             'directly in chat', 'Opt-in export only',
                             'Step Into', 'policies/walkthrough.md',
                             'explicit approval of the exact edit', 'Refine procedure')
    expect(targets.scan(/^## (.*)$/).flatten).to eq(
      ['File', 'Method or function', 'Selected code', 'Git commit', 'Git diff', 'Implementation Slice']
    )
    expect(targets).to include('Read exact revised or parent source', 'Preserve direction, baseline, and path scope',
                               'Bind verification claims to the checked attempt and Source Identity')
    expect(standard).to include('Chat-first, opt-in export', '3–5 High-Value Breakpoints',
                                'State-Delta Table', 'Output / State Delta',
                                '15–30 trickiest lines', 'directly above',
                                '<details>', 'Step Into',
                                'Illustrative', 'Real test fixture', 'Executed trace',
                                'policies/walkthrough.md')
  end

  it 'publishes Runtime-Grounded Walkthrough orchestration, instrumentation rules, and fallback guidance' do
    entry = File.read(File.join(package, 'references/walkthrough/walkthrough.md'))
    targets = File.read(File.join(package, 'references/walkthrough/source-targets.md'))
    standard = File.read(File.join(package, 'references/walkthrough/standard.md'))
    interaction = File.read(File.join(package, 'references/interaction.md'))

    expect(interaction).to include('Two-Phase Capture', 'Static Fallback')
    expect(entry).to include('walkthrough begin', 'walkthrough capture', 'walkthrough abort',
                             'Single Happy-Path Igniter', 'Acceptance Tests',
                             'Universal Instrumentation Rules', 'trace_path', 'return value',
                             'unmodified source', 'stdout', 'untracked files', 'stale_lock_present',
                             'Static Fallback')
    expect(targets).to include('Static Fallback', 'happy-path test')
    expect(standard).to include('Structural Signal', 'scalar micro-operations',
                                'source badges', 'test commands', 'Static Fallback')
  end

  it 'executes walkthrough begin, capture, and abort through the packaged skill launcher' do
    Dir.mktmpdir('cw-packaged-walkthrough-') do |dir|
      project = File.join(dir, 'repo')
      FileUtils.mkdir_p(project)
      Open3.capture2e('git', '-C', project, 'init', '-q')
      Open3.capture2e('git', '-C', project, 'config', 'user.email', 'pkg@example.com')
      Open3.capture2e('git', '-C', project, 'config', 'user.name', 'Pkg')
      File.write(File.join(project, 'demo.rb'), "def ok\n  true\nend\n")
      Open3.capture2e('git', '-C', project, 'add', 'demo.rb')
      Open3.capture2e('git', '-C', project, 'commit', '-qm', 'init')

      launcher = File.join(package, described_class::LAUNCHER)
      started = installed_command(launcher, project, 'walkthrough', 'begin')
      trace_path = started.fetch('trace_path')
      File.write(File.join(project, 'demo.rb'), "# temp\n")
      aborted = installed_command(launcher, project, 'walkthrough', 'abort')
      expect(aborted).to eq('status' => 'aborted', 'baseline_sha' => started.fetch('baseline_sha'))
      expect(File.exist?(trace_path)).to be(false)

      restarted = installed_command(launcher, project, 'walkthrough', 'begin')
      trace_path = restarted.fetch('trace_path')
      cmd = %(ruby -rjson -e 'File.write(#{trace_path.inspect}, {file:"demo.rb",line:1,label:"ok",data:{v:1}}.to_json)')
      captured = installed_command(launcher, project, 'walkthrough', 'capture', '--cmd', cmd)
      expect(captured['status']).to eq('ok')
      expect(captured['events'].length).to eq(1)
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
      check_status(moved_cli, project)
      start_route = installed_command(moved_cli, project, '--slice', 'demo', 'interact', 'design')
      guides = start_route.fetch('next_guides')
      expect(guides).not_to be_empty
      expect(guides).to all(start_with("#{File.realpath(moved)}/"))
      expect(guides).to all(satisfy { |path| File.file?(path) })

      cli = File.join(directory, 'launcher')
      File.symlink(moved_cli, cli)
      check_status(cli, project)
      output, status = Open3.capture2e(RbConfig.ruby, cli, '--project', moved, 'interact', 'status', chdir: directory)
      expect(status).not_to be_success
      expect(output).to include('outside the installed Skill')
      expect(Dir.children(project)).to be_empty
    end
  end

  it 'ships the plain-English Design Standard and excludes pseudocode and manual IDs' do
    files = files_at(package)
    reference = 'behavioral-pseudocode-specification.md'

    expect(files).not_to have_key("references/#{reference}")
    expect(files.fetch('references/design/design.md')).to include('](standard.md)', '](review.md)')
    standard = files.fetch('references/design/standard.md').dup.force_encoding(Encoding::UTF_8)
    expect(standard)
      .to include('Goal & Scope', 'Usage', 'Sketch & Data', 'Rules & Edge Cases', 'Assumptions & Trade-offs',
                  'Mental Model → Markdown Presentation', 'sequenceDiagram', 'stateDiagram-v2',
                  'Scenario / Condition', 'Rationale / Cost', '[!IMPORTANT]', '<details>',
                  'Mechanical Classification Rules', 'Reasonable Disagreement Test', 'No Duplication with `Usage`',
                  'Input:', 'Output:', 'Core Invariants (Max 3–5)', 'One-Way Door',
                  'Assumption (Defaulted To)', 'Impact if Wrong',
                  'Agent Guardrails: Out of Scope / Non-Goals',
                  'Agent Guardrails: Technical-Defensive Edge Cases',
                  'None — all decisions in this slice are reversible and fully specified.',
                  'Mermaid Syntax Rules', 'snake_case', 'minimal example schema',
                  'one-line responsibility comment')
  end

  it 'ships the five-section draft template and Markdown review contract' do
    files = files_at(package)
    draft = files.fetch('assets/design-draft.md').dup.force_encoding(Encoding::UTF_8)
    guidance = files.fetch('references/design/design.md')
    review = files.fetch('references/design/review.md')

    expect(draft.scan(/^## (.*)$/).flatten).to eq(
      ['Goal & Scope', 'Usage', 'Sketch & Data', 'Rules & Edge Cases', 'Assumptions & Trade-offs']
    )
    expect(draft).to include('| Scenario / Condition | Expected Behavior |',
                             '| Assumption (Defaulted To) | Alternative Considered | Impact if Wrong |',
                             '| Decision | Chosen | Alternative | Rationale / Cost |',
                             '### Core Invariants (Max 3–5)', '### Assumptions', '### One-Way Door Trade-offs',
                             'Agent Guardrails: Out of Scope / Non-Goals',
                             'Agent Guardrails: Technical-Defensive Edge Cases & Test Checklist',
                             'Agent Guardrails: Reversible / Local Implementation Choices',
                             '<details>')
    expect(draft.index('Core Domain & Collaboration Skeleton')).to be < draft.index('Optional Mermaid diagram')
    expect(draft).not_to include('CONCEPT-001', 'BLOCK-001', '### Concrete Data Trace')
    expect(guidance).to include('diff', 'v(N+1).md', 'Mechanical Classification Rules')
    expect(review).to include('**Approve**', '**Feedback**', 'edit `vN.md` directly on disk', '"feedback":',
                              '**Assumptions**', 'Agent Guardrails')
    expect(files.fetch('references/implementation/requirements.md')).to include('Agent Guardrails')
    expect(files.fetch('references/implementation/verification.md')).to include('Agent Guardrails')
  end

  it 'loads personal preferences from the active authoring instructions within the approval boundaries' do
    files = files_at(package)
    workflow = File.dirname(workflow_guide)
    design = files.fetch('references/design/design.md')
    implementation = files.fetch('references/implementation/implementation.md')
    guide = files.fetch("#{workflow}/personal-comprehension-policy.md")

    expect(design).to include('run `personal-policy design`', 'Apply any returned preferences to the draft')
    expect(implementation).to include('`personal-policy implementation [LANGUAGE ...]`',
                                      'apply any compatible preferences')
    expect(guide).to include('Preserve the higher-priority requirement',
                             'Tell the developer which preference conflicts',
                             'keep that interface even if the personal policy prefers a nullable fee',
                             'personal-policy apply APPROVED_SHA256')
    %w[implementation/requirements.md implementation/test-preparation.md
       implementation/verification.md].each do |phase|
      expect(files.fetch("references/#{phase}")).not_to include('personal-policy')
    end
  end

  it 'requires prepared Acceptance Tests and Unit Tests with one-shot writes' do
    implementation = File.read(File.join(package, 'references/implementation/implementation.md'))
    preparation = File.read(File.join(package, 'references/implementation/test-preparation.md'))
    commit_gate = File.read(File.join(package, 'references/implementation/commit-gate.md'))

    expect(preparation).to include('before implementing the corresponding behavior', 'in one write',
                                   'spec/acceptance/')
    expect(implementation).to include('Acceptance Tests', 'Unit Tests', 'RED', 'GREEN', 'REFACTOR', 'commit-source',
                                      'structural_decisions', 'build-design.md',
                                      'spec/acceptance/', 'spec/unit/', 'Data.define',
                                      'Never couple unit tests to `private` methods')
    expect(commit_gate).to include('git_commit', 'test_commands', 'In one atomic step')
    expect(commit_gate).not_to include('file_manifest')
  end

  it 'verifies git_commit source, test_runs, and summary without implementation-discoveries' do
    verification = File.read(File.join(package, 'references/implementation/verification.md'))

    expect(verification).to include('git_commit', 'test_runs', 'Unit Testing Assessment', 'verification_gap',
                                    'spec/acceptance/', 'spec/unit/', 'Report missing required Unit Tests as a finding')
    expect(verification).not_to include('file_manifest', 'implementation-discoveries')
  end

  it 'delivers verified source for review, refinement, or finish and makes walkthroughs optional' do
    entry = File.read(File.join(package, 'SKILL.md'))
    workflow = File.read(File.join(package, workflow_guide))
    refine = File.read(File.join(package, 'references/implementation/refine.md'))

    build_design = File.read(File.join(package, 'references/implementation/build-design.md'))

    expect(entry).to include('After human Design Approval, continue through Requirements',
                             'when the developer explicitly chooses Finish')
    expect(workflow).to include('Link the actual source or diff', '**Walkthrough / Explain**', '**Refine**',
                                '**Finish**', 'Walkthrough guide', 'build-design.md',
                                'Tested: X/Y; Gaps/Not Tested: Z', '⚠️ Not Tested')
    expect(refine).to include('Keep the current slice branch and worktree', 'commit-source', 'Independent Verification',
                              'build-design.md')
    expect(build_design).to include('Mandatory final artifact',
                                    'No structural delta from Approved Design',
                                    'docs/designs/<slice-id>.md',
                                    're-read the actual source files',
                                    'versions/vN/vN.md',
                                    'Structural Delta', '🟢 As Designed', '🔵 Added', '🟡 Modified', '🔴 Removed',
                                    '```diff', 'Verification & Coverage', '✅ Tested', '⚠️ Not Tested',
                                    'Unchanged from Approved Design',
                                    'Goal & Scope', 'Usage', 'Sketch & Data',
                                    'Rules & Edge Cases', 'Assumptions & Trade-offs',
                                    'Never abbreviate, summarize, or omit unchanged sections',
                                    'external input/configuration example schemas',
                                    'one-line responsibility comment',
                                    'spec/acceptance/', 'spec/unit/', 'snake_case')
  end

  it 'uses the same explicitly accepted policy edit after Design Approval and verified refinement' do
    refine = File.read(File.join(package, 'references/implementation/refine.md'))
    design = File.read(File.join(package, 'references/design/review.md'))
    policy_path = File.join(package, File.dirname(workflow_guide), 'personal-comprehension-policy.md')
    guide = File.read(policy_path)

    expect(refine).to include('propose a Personal Policy update',
                              'personal-comprehension-policy.md#grow-a-personal-policy')
    expect(design).to include('personal-comprehension-policy.md#grow-a-personal-policy',
                              'without blocking downstream work')
    expect(guide).to include('**Accept**, **Edit / Clarify**, or **Decline**', 'After explicit acceptance',
                             'Approved behavioral requirements and required workflow guarantees', 'Decline leaves')
  end

  it 'keeps Design Approval handoff quiet by default with a gentle cw learn reminder when warranted' do
    review = File.read(File.join(package, 'references/design/review.md'))

    expect(review).to include('## After Design Approval', 'Move quietly to Requirement Extraction',
                              'Gentle `cw learn` reminder (only when warranted)')
  end

  it 'applies Design preferences before drafting while preserving approved requirements' do
    design = File.read(File.join(package, 'references/design/design.md'))

    expect(design).to include('Before drafting or revising, run `personal-policy design`',
                              'keep the required behavior and explain the conflict')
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
      'DISABLE_TELEMETRY' => '1', 'CW_PERSONAL_POLICY_DIR' => nil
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
    # A project install must leave the existing global installation in place.
    flags = []
    flags << '--global' if global
    flags << '--copy' if copy
    skills(env, project, '--yes', '--agent', 'codex', '--agent', 'claude-code',
           '--agent', 'opencode', '--agent', 'cursor', '--agent', 'gemini-cli', '--skill', 'cw', *flags)
    root = global ? home : project
    verify_installed_payload(root, project, directory, copy:)
    other_skills.each { |path| expect(File.read(path)).to eq('Existing Skill') }
    expect(File).not_to be_exist(File.join(project, '.comprehension-workflow'))
  end

  def verify_installed_payload(root, project, directory, copy:)
    canonical = installed_cw(root)
    claude = File.join(root, '.claude/skills/cw')
    expect(File.symlink?(claude)).to eq(!copy)
    expect(File.realpath(claude)).to eq(File.realpath(canonical)) unless copy
    [canonical, claude].each do |skill|
      expect(files_at(File.realpath(skill))).to eq(files_at(package))
      check_status(File.join(skill, described_class::LAUNCHER), project)
    end
    moved = File.join(directory, 'relocated skill')
    File.rename(canonical, moved)
    check_status(File.join(moved, described_class::LAUNCHER), project)
  end

  def installed_cw(root)
    parent = File.join(root, '.agents/skills')
    expect(Dir.children(parent)).to contain_exactly('cw', 'other-skill')
    File.join(parent, 'cw')
  end

  def verify_policy_and_walkthrough(cli, project, env)
    walkthrough = installed_command(cli, project, 'interact', 'walkthrough', 'Payment#process', env:)
    expect(walkthrough).to include('route' => 'walkthrough', 'arguments' => ['Payment#process'])
    expect(installed_command(cli, project, 'personal-policy', 'walkthrough', env:)).to eq([])
    setup = installed_command(cli, project, 'personal-policy', 'init', env:)
    expect(setup.fetch('created').size).to eq(3)

    learn = installed_command(cli, project, 'interact', 'learn', 'Trace states.', env:)
    expect(learn).to include('route' => 'learn')
    expect(learn.fetch('policy')).to include('configured' => true)
    verify_approved_policy_edit(cli, project, env)
  end

  def verify_approved_policy_edit(cli, project, env)
    content = "# Walkthrough\n\nTrace state changes.\n"

    request = JSON.generate('target' => 'policies/walkthrough.md', 'operation' => 'add', 'content' => content)
    proposal = installed_command(cli, project, 'personal-policy', 'propose', '-', env:, input: request)
    expect(File.read(proposal.fetch('path'))).to eq("# Walkthrough\n")
    approved = proposal.fetch('approval_sha256')
    result = installed_command(cli, project, 'personal-policy', 'apply', approved, env:)
    expect(result).to include('status' => 'applied')
    expect(installed_command(cli, project, 'personal-policy', 'walkthrough', env:).first)
      .to include('content' => content)
  end

  it 'discovers and installs the package via Skills CLI in both scopes and modes' do
    skip 'Set CW_SKILLS_CLI_TEST=1 to run the Skills CLI integration test' unless ENV['CW_SKILLS_CLI_TEST'] == '1'

    Dir.mktmpdir('cw-skills-cli') do |directory|
      env = isolated_environment(File.join(directory, 'discovery'))
      project = FileUtils.mkdir_p(File.join(directory, 'discovery/project')).first
      output = skills(env, project, '--list').gsub(/\e\[[\d;]*m/, '')
      expect(output).to match(/Found 1 skill\b/)
      skills(env, project, '--skill', 'cw', '--agent', 'codex', '--yes')
      root = File.join(project, '.agents/skills')
      expect(Dir.children(root)).to eq(['cw'])
      cli = File.join(root, 'cw', described_class::LAUNCHER)
      verify_policy_and_walkthrough(cli, project, env)
      [false, true].repeated_permutation(2).each do |global, copy|
        verify_install(File.join(directory, "#{global}-#{copy}"), global:, copy:)
      end
    end
  end
end
