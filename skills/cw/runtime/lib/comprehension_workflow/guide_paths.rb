# frozen_string_literal: true

module ComprehensionWorkflow
  # Resolves bundled guide and template paths for both dev checkouts and packaged Skill bundles.
  class GuidePaths
    ROUTE_GUIDES = {
      'start' => %w[guide:implementation/commit-gate.md guide:design/design.md
                    guide:design/standard.md template:design-draft.md],
      'refine' => %w[guide:implementation/refine.md guide:implementation/implementation.md],
      'walkthrough' => %w[guide:walkthrough/walkthrough.md guide:walkthrough/standard.md
                          guide:walkthrough/source-targets.md],
      'learn' => %w[guide:personal-comprehension-policy.md],
      'init' => %w[guide:personal-comprehension-policy.md],
      'policy' => %w[guide:personal-comprehension-policy.md]
    }.freeze

    STATE_GUIDES = {
      %w[design initialize] => %w[guide:design/design.md guide:design/standard.md template:design-draft.md],
      %w[design draft] => %w[guide:design/design.md guide:design/standard.md template:design-draft.md],
      %w[design revise] => %w[guide:design/design.md guide:design/standard.md template:design-draft.md],
      %w[design record_defect] => %w[guide:design/design.md template:artifact-contract.md],
      %w[design_review decide] => %w[guide:design/review.md],
      %w[requirement_extraction extract] => %w[guide:implementation/requirements.md template:artifact-contract.md],
      %w[test_preparation prepare] => %w[guide:implementation/test-preparation.md template:artifact-contract.md],
      %w[implementation implement] => %w[guide:implementation/implementation.md guide:implementation/commit-gate.md],
      %w[implementation repair] => %w[guide:implementation/implementation.md guide:implementation/commit-gate.md],
      %w[implementation repair_after_block] => %w[guide:implementation/implementation.md
                                                  guide:implementation/commit-gate.md],
      %w[implementation refresh_candidate] => %w[guide:implementation/implementation.md
                                                 guide:implementation/commit-gate.md],
      %w[verification verify] => %w[guide:implementation/verification.md template:artifact-contract.md],
      %w[verification record_completion] => %w[guide:implementation/build-design.md guide:implementation-workflow.md]
    }.freeze

    # @param root [String, nil] optional Skill or repository root override
    def initialize(root = nil)
      @root = root || detect_root
      @packaged = File.file?(File.join(@root, 'SKILL.md')) && File.directory?(File.join(@root, 'assets'))
    end

    # @param route [String] interaction route name
    # @return [Array<String>] resolved guide/template paths
    def for_route(route)
      resolve_all(ROUTE_GUIDES.fetch(route, []))
    end

    # @param phase [String] workflow phase
    # @param action [String] workflow action
    # @return [Array<String>] resolved guide/template paths for the phase/action
    def for_state(phase, action)
      return [] if phase == 'complete' || action == 'done'

      resolve_all(STATE_GUIDES.fetch([phase, action], []))
    end

    private

    def detect_root
      base = File.expand_path('../..', __dir__)
      File.basename(base) == 'runtime' ? File.expand_path('..', base) : base
    end

    def resolve_all(entries)
      entries.map do |entry|
        kind, relative = entry.split(':', 2)
        kind == 'template' ? template(relative) : guide(relative)
      end
    end

    def guide(relative)
      @packaged ? File.join(@root, 'references', relative) : File.join(@root, 'skill/references', relative)
    end

    def template(relative)
      @packaged ? File.join(@root, 'assets', relative) : File.join(@root, 'templates', relative)
    end
  end
end
