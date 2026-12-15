# frozen_string_literal: true

require_relative 'guide_paths'
require_relative 'personal_policy'

module ComprehensionWorkflow
  # Presents the controller's result in developer-facing language.
  class InteractionStatus
    PHASES = {
      'design' => 'Design',
      'design_review' => 'Design Review',
      'requirement_extraction' => 'Requirements',
      'test_preparation' => 'Test Preparation',
      'implementation' => 'Implementation',
      'verification' => 'Independent Verification',
      'verified_review' => 'Verified Review',
      'complete' => 'Completed'
    }.freeze

    STANDALONE = ['cw walkthrough', 'cw learn', 'cw policy', 'cw help'].freeze
    ACTIONS = {
      'draft' => 'Draft the design for this slice.',
      'revise' => 'Revise the draft using the saved feedback or Design Defect.',
      'decide' => 'Review the Markdown draft and approve it or provide feedback.',
      'extract' => 'Extract requirements from the Approved Design.',
      'prepare' => 'Prepare Acceptance Tests for the requirements.',
      'implement' => 'Continue test-driven implementation.',
      'verify' => 'Independently verify the candidate against the Approved Design.',
      'repair' => 'Repair the failed verification findings and verify again.',
      'repair_after_block' => 'Use the saved block resolution to repair and verify again.',
      'refresh_candidate' => 'Check the changed scope, capture a fresh candidate, and verify again.',
      'record_defect' => 'Record the Design Defect and resolve the consequential design decision.',
      'record_block' => 'Record what is blocking progress and request the missing decision or input.',
      'resolve_block' => 'Resolve the recorded blocker before continuing.',
      'record_completion' => 'Choose Walkthrough / Explain, Refine, or Finish.',
      'done' => 'Review the saved result or start another slice.'
    }.freeze
    HUMAN_ACTIONS = %w[decide record_defect record_block resolve_block record_completion].freeze
    REFERENCE_FIELDS = %w[design approval feedback design_defect requirements test_plan
                          implementation verification refines block block_resolution completion].freeze

    # @param current [String] display label when no checked slice can be presented
    # @param message [String] the next useful action
    # @return [Hash] workflow status without a checked slice
    def self.unselected(current, message)
      { 'current' => current, 'mode' => current == 'Not Started' ? 'Idle' : 'Human Decision', 'next' => message,
        'phases' => progress(nil, current == 'Not Started' ? 'upcoming' : 'unknown'),
        'actions' => ['cw start', 'cw init', *STANDALONE] }
    end

    # @param active [String, nil] checked phase to highlight
    # @param fallback [String] status when a phase cannot be established
    # @return [Array<Hash>] ordered phases and their display states
    def self.progress(active, fallback)
      position = PHASES.keys.index(active)
      PHASES.map.with_index do |(id, label), index|
        { 'id' => id, 'label' => label, 'state' => position ? progress_marker(index, position) : fallback }
      end
    end

    def self.progress_marker(index, position)
      return 'completed' if index < position || position == PHASES.size - 1
      return 'current' if index == position

      'upcoming'
    end
    private_class_method :progress_marker

    # @param store [ArtifactStore] the slice's checked artifact store
    # @param state [Hash] status returned by the workflow controller
    def initialize(store, state)
      @store = store
      @state = state
      @action = state.fetch('action')
      @phase = @action == 'record_completion' ? 'verified_review' : state.fetch('phase')
    end

    # @return [Hash] progress, legal actions, and references for the checked state
    def to_h
      references = checked_references
      block = @store.record(references['block']) if references['block']
      source = @store.record(references['implementation'])['source'] if references['implementation']
      report_path = references['verification'] || references['refines']
      report = @store.record(report_path)['result'] if report_path
      refinement = refinement_route(report)
      {
        'slice_id' => @store.slice_id, 'artifact_root' => @store.root, 'controller' => @state, 'current' => current,
        'mode' => mode, 'next' => ACTIONS.fetch(@action), 'actions' => actions(refinement), 'refinement' => refinement,
        'phases' => self.class.progress(block&.fetch('phase', nil) || @phase, 'unknown'),
        'references' => references, 'source' => source, 'verification' => verification(report),
        'build_design' => @state['build_design'], 'blocker' => blocker(block, report),
        'next_guides' => next_guides, 'loaded_policies' => loaded_policies
      }.compact
    end

    private

    def next_guides
      guides = GuidePaths.new.for_state(@state.fetch('phase'), @action)
      guides unless guides.empty?
    end

    def loaded_policies
      phase = @state.fetch('phase')
      return unless %w[design implementation].include?(phase)

      PersonalPolicy.new(@store.project).loaded_paths(phase, all_languages: phase == 'implementation')
    end

    def checked_references
      references = @state.slice(*REFERENCE_FIELDS).compact
      completion = references['completion']
      references.merge!(@store.record(completion).slice(*REFERENCE_FIELDS)) if completion
      version = @state['version']
      references['design'] ||= @store.design(version) if version
      references
    end

    def current
      return 'Blocked' if @phase == 'blocked'

      PHASES.fetch(@phase)
    end

    def mode
      return 'Complete' if @action == 'done'

      HUMAN_ACTIONS.include?(@action) ? 'Human Decision' : 'Autonomous'
    end

    def actions(refinement)
      main = case @action
             when 'decide' then ['Approve', 'Submit feedback', 'cw resume']
             when 'record_completion' then ['Walkthrough / Explain', 'Finish', 'cw resume']
             when 'done' then ['Inspect completed artifacts', 'cw start']
             when 'draft', 'revise' then ['cw design', 'cw resume', 'Inspect current artifacts']
             when 'resolve_block' then ['Provide required input', 'cw resume', 'Inspect current artifacts']
             else ['cw resume', 'Inspect current artifacts']
             end
      main.insert(1, 'cw refine') if refinement
      [*main, 'cw status', *STANDALONE]
    end

    def refinement_route(report)
      return 'refine' if @action == 'record_completion' || (@action == 'refresh_candidate' && report == 'conformant')

      nil
    end

    def verification(result)
      return unless result
      return 'Archived conformant report' if @action == 'done'
      return 'Stale source. The report is historical.' if @action == 'refresh_candidate'
      return 'Current conformant report' if @action == 'record_completion'
      return 'Earlier conformant report for the refinement baseline' if result == 'conformant'

      "Report outcome: #{result.tr('_', ' ')}"
    end

    def blocker(block, report)
      return block.values_at('reason', 'needed').join(' ') if block
      return 'Candidate source has changed.' if @action == 'refresh_candidate'
      return if report.nil? || report == 'conformant'

      "Independent Verification reported #{report.tr('_', ' ')}."
    end
  end
end
