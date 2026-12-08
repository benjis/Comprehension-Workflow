# frozen_string_literal: true

module ComprehensionWorkflow
  # Derives the next workflow action from the slice files.
  class WorkflowStatus
    include RecordFields

    REPAIR_LIMIT = 2

    # @param store [ArtifactStore] artifact and project paths
    # @param checks [RecordChecks] validator for contract records
    # @param source [SourceIdentity] candidate source validator
    # @param recovery [RecoveryChecks] validation for archived records and sequences
    def initialize(store, checks, source, recovery)
      @store = store
      @checks = checks
      @source = source
      @recovery = recovery
    end

    # @return [Hash] phase, next action, and relevant paths derived from saved artifacts
    def status
      @recovery.validate!
      return state('design', 'initialize') unless store.exist?('slice.json')

      @checks.check('slice.json')
      return completion_status if store.exist?('completion.json')

      version = store.versions.last
      block = open_block
      return state('blocked', 'resolve_block', version, 'block' => block) if block
      return state('design', 'draft') unless version

      design_status(version)
    end

    # @param base [String] design version directory
    # @return [Array<String, nil>] current requirements and matching test plan paths
    def current_inputs(base)
      requirements = store.numbered("#{base}/requirements").last
      return [nil, nil] unless requirements

      @checks.check(requirements)
      plan = store.numbered("#{base}/test-plans").reverse.find do |path|
        @checks.check(path)['requirements'] == requirements
      end
      [requirements, plan]
    end

    # @param current [Hash] checked workflow status
    # @param requested [String, nil] baseline report supplied for the new attempt
    # @return [void]
    def authorize_refinement(current, requested)
      action = current.fetch('action')
      baseline = current['refines']
      verification = current['verification']
      if action == 'record_completion' || (action == 'refresh_candidate' && verification && requested == verification)
        baseline = verification
        report = @checks.check(baseline)
        assert(report['result'] == 'conformant' && !@checks.legacy_evidence?(report),
               'refines requires conformant source-bound verification')
      end
      assert(requested == baseline, 'refines must reference the conformant verification for this refinement')
    end

    # @param version [String] requested new Design Draft version
    # @param bytes [String] exact Markdown to save
    # @return [void] whether the new draft follows the saved review decision
    def authorize_draft(version, bytes)
      current = status
      assert(!%w[complete blocked].include?(current['phase']), 'cannot draft a new version in this phase')
      assert(current['action'] != 'initialize', 'save slice.json before creating a draft')
      prior = current['version']
      return assert(version == 'v1.0', 'the initial version must be v1.0') unless prior

      assert(%w[draft revise present decide].include?(current['action']),
             'a new draft requires a pending design, feedback, rejection, or recorded defect')
      check_revision(version, bytes, current)
    end

    private

    attr_reader :store

    def check_revision(version, bytes, current)
      prior = current.fetch('version')
      major, minor = prior.delete_prefix('v').split('.').map(&:to_i)
      next_minor = "v#{major}.#{minor + 1}"
      next_major = "v#{major + 1}.0"
      if current.key?('feedback')
        assert(version == next_minor, 'invalid next design version: submitted feedback requires a minor revision')
        assert(Digest::SHA256.hexdigest(bytes) != store.design(prior).fetch('sha256'),
               'revise the Design Draft to address the saved feedback')
      else
        assert(version == next_major || (version == next_minor && current['action'] != 'revise'),
               'invalid next design version')
      end
    end

    def state(phase, action, version = nil, fields = {})
      { 'slice_id' => store.slice_id, 'phase' => phase, 'action' => action, 'version' => version }.merge(fields)
    end

    def completion_status
      complete = @checks.check('completion.json')
      version = complete.dig('design', 'version')
      store.numbered("versions/#{version}/verification").each { |path| @checks.check(path) }
      state('complete', 'done', version, 'completion' => 'completion.json')
    end

    def open_block
      store.numbered('blocks').reverse.find { |path| @checks.check(path)['resolved_at'].nil? }
    end

    def design_status(version)
      design = store.design(version)
      base = "versions/#{version}"
      review = "#{base}/review.json"
      decision = "#{base}/decision.json"
      unless store.exist?(review)
        assert(!store.exist?(decision), "#{decision}: review record is missing")
        return state('design_review', 'present', version, 'design' => design)
      end

      @checks.check(review)
      unanswered = unanswered_clarifications(base)
      unless store.exist?(decision)
        fields = { 'design' => design, 'review' => review }
        fields['unanswered_clarifications'] = unanswered unless unanswered.empty?
        return state('design_review', 'decide', version, fields)
      end

      case @checks.check(decision)['decision']
      when 'feedback' then state('design', 'revise', version, 'feedback' => decision)
      when 'reject' then state('design', 'revise', version, 'rejection' => decision)
      else approved_status(version, base)
      end
    end

    def unanswered_clarifications(base)
      store.numbered("#{base}/clarifications").reject { |path| @checks.check(path).key?('answer') }
    end

    def approved_status(version, base)
      defect = "#{base}/design-defect.json"
      if store.exist?(defect)
        @checks.check(defect)
        return state('design', 'revise', version, 'design_defect' => defect)
      end

      latest = store.numbered("#{base}/implementation").last
      return implementation_status(version, base, latest) if latest

      preparation_status(version, base)
    end

    def preparation_status(version, base)
      requirements, plan = current_inputs(base)
      return state('requirement_extraction', 'extract', version) unless requirements

      fields = { 'requirements' => requirements, 'test_plan' => plan }
      if plan && @checks.check(plan, live: true)['prepared_at']
        state('implementation', 'implement', version, fields)
      else
        state('test_preparation', 'prepare', version, fields)
      end
    end

    def implementation_status(version, base, latest)
      implementation = @checks.check(latest)
      fields = { 'implementation' => latest, 'requirements' => implementation['requirements'],
                 'test_plan' => implementation['test_plan'] }
      fields['refines'] = implementation['refines'] if implementation.key?('refines')
      if implementation['status'] == 'in_progress'
        fields['requirements'], fields['test_plan'] = current_inputs(base)
        return state('implementation', 'resume_attempt', version, fields)
      end

      report_path, report = latest_report(base, latest)
      fields['verification'] = report_path if report_path
      action = report_action(report_path, report, base, fields)
      return state(*action, version, fields) if action

      if @checks.legacy_evidence?(implementation) || !@source.current?(implementation['source'])
        return state('implementation', 'refresh_candidate', version,
                     fields)
      end
      return state('verification', 'verify', version, fields) if !report || @checks.legacy_evidence?(report)

      state('verification', 'record_completion', version, fields)
    end

    def latest_report(base, implementation)
      match = [nil, nil]
      store.numbered("#{base}/verification").each do |path|
        report = @checks.check(path)
        match = [path, report] if report['implementation'] == implementation
      end
      match
    end

    def report_action(path, report, base, fields)
      return unless report

      case report['result']
      when 'design_defect' then %w[design record_defect]
      when 'unresolved'
        recovery_action(path, fields)
      when 'repair_needed'
        repairs = store.numbered("#{base}/implementation").count { |path| store.record(path).key?('responds_to') }
        repairs >= REPAIR_LIMIT ? recovery_action(path, fields) : %w[implementation repair]
      end
    end

    def recovery_action(report_path, fields)
      resolution = store.numbered('blocks').reverse.find do |path|
        block = @checks.check(path)
        block['resolved_at'] && block['evidence'].include?(report_path)
      end
      return %w[blocked record_block] unless resolution

      fields['block_resolution'] = resolution
      %w[implementation repair_after_block]
    end
  end
end
