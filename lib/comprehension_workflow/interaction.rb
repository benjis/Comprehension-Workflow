# frozen_string_literal: true

require_relative 'interaction_status'
require_relative 'guide_paths'
require_relative 'package_version'
require_relative 'artifacts'
require_relative 'policy/store'
require_relative 'implementation/git'

module ComprehensionWorkflow
  # Routes developer intentions to the existing Workflow and Walkthrough procedures.
  class Interaction
    COMMANDS = {
      'help' => 'Show CW commands.',
      'status' => 'Show workflow progress and available actions.',
      'start' => 'Start a new Implementation Slice.',
      'resume' => 'Continue a saved slice.',
      'design' => 'Start or continue permitted Design work.',
      'refine' => 'Improve a verified slice and re-verify it.',
      'walkthrough' => 'Explain a file, method, selection, commit, diff, or slice.',
      'learn' => 'Propose a reusable Personal Policy preference.',
      'policy' => 'Inspect Personal Policy and its configuration.',
      'init' => 'Set up optional Personal Policy files.',
      'version' => 'Show the CW package version.'
    }.freeze
    SLICE_COMMANDS = %w[status start resume design refine].freeze

    # @param project [String] the target project directory
    # @param slice [String, nil] an explicitly selected slice
    def initialize(project, slice = nil)
      @project = project
      @slice = slice
    end

    # @param args [Array<String>] short command and its arguments
    # @return [Hash] presentation data or the next agent procedure
    def run(args)
      command, *arguments = args
      command ||= 'status'
      raise ArtifactError, 'Unknown CW command. Use cw help.' unless COMMANDS.key?(command)

      return { 'commands' => COMMANDS } if command == 'help'
      return { 'route' => 'version', 'version' => PackageVersion.read } if command == 'version'
      return side_action(command, arguments) unless SLICE_COMMANDS.include?(command)

      status = selection(command)
      return status if command == 'status' || status['route'] == 'select'

      route = workflow_route(command, status)
      guides = GuidePaths.new.for_route(route)
      policies = route_policies(route)
      status.merge('route' => route, 'arguments' => arguments).tap do |result|
        result['next_guides'] = guides unless guides.empty?
        result['loaded_policies'] = policies if policies
        result['message'] = unavailable(command, status) if route == 'unavailable'
      end
    end

    private

    def route_policies(route)
      case route
      when 'start' then Policy::Store.new(@project).loaded_paths('design')
      when 'refine' then Policy::Store.new(@project).loaded_paths('implementation', all_languages: true)
      end
    end

    def side_action(command, arguments)
      policy = Policy::Store.new(@project)
      report = case command
               when 'walkthrough' then policy.report('walkthrough')
               when 'policy' then policy.report(*arguments)
               else policy.report
               end
      guides = GuidePaths.new.for_route(command)
      result = {
        'route' => command, 'arguments' => arguments, 'project' => @project,
        'slice_id' => @slice, 'policy' => report, 'next_guides' => (guides unless guides.empty?)
      }.compact
      result['existing_policies'] = policy.existing_policies if command == 'learn'
      result
    end

    def selection(command)
      return explicit_selection if @slice
      return not_started if command == 'start'

      slices = projects.flat_map { |project| ArtifactStore.slice_ids(project).map { |id| checked(id, project) } }
      choose(slices, not_started)
    rescue ArtifactError, SystemCallError => e
      integrity_error(e)
    end

    def explicit_selection
      local = checked(@slice, @project)
      return local unless local['current'] == 'Not Started'

      ArtifactStore.slice_ids(@project)
      choose((projects - [@project]).map { |project| checked(@slice, project) }, local)
    end

    def projects
      linked = Implementation::Git.worktrees(@project).keys.select { |path| File.directory?(path) && !File.symlink?(path) }
      [@project, *linked.map { |path| File.realpath(path) }].uniq
    end

    def choose(slices, fallback)
      slices = slices.reject { |state| state['current'] == 'Not Started' }
      return fallback if slices.empty?
      return slices.first if slices.one?

      active = slices.reject { |state| state['current'] == 'Completed' }
      return active.first if active.one?

      choices = slices.map { |state| state.slice('slice_id', 'project', 'current', 'next', 'blocker') }
      InteractionStatus.unselected('Select a slice', 'Choose which slice to use.').merge(
        'route' => 'select', 'project' => @project, 'slices' => choices
      )
    end

    def checked(id, project)
      artifacts = Artifacts.new(project, id)
      state = artifacts.status
      return not_started.merge('slice_id' => id, 'project' => project) if state['action'] == 'initialize'

      InteractionStatus.new(artifacts.store, state).to_h.merge('project' => project)
    rescue ArtifactError, SystemCallError => e
      integrity_error(e).merge('slice_id' => id, 'project' => project)
    end

    def not_started
      InteractionStatus.unselected('Not Started', 'Start a slice with a goal and scope.').merge('project' => @project)
    end

    def integrity_error(error)
      InteractionStatus.unselected('Integrity Error', 'Restore the original records and check status again.').merge(
        'project' => @project, 'blocker' => error.message
      )
    end

    def workflow_route(command, status)
      if status['current'] == 'Not Started'
        return %w[start design].include?(command) ? 'start' : 'unavailable'
      end
      return 'unavailable' if status['current'] == 'Integrity Error'
      return 'resume' if command == 'resume'
      return status.fetch('refinement', 'unavailable') if command == 'refine'
      return 'unavailable' unless command == 'design'

      case status.dig('controller', 'phase')
      when 'design' then 'design'
      when 'design_review' then 'design_review'
      else 'unavailable'
      end
    end

    def unavailable(command, status)
      return status['blocker'] if status['current'] == 'Integrity Error'

      case command
      when 'start' then 'This slice ID already exists. Use cw resume or choose a new ID.'
      when 'resume' then 'There is no saved slice here. Use cw start to create one.'
      when 'refine' then 'Refinement requires an open slice with conformant verification or a saved refinement attempt.'
      else "Design cannot start from #{status['current']}. Follow the current workflow action."
      end
    end
  end
end
