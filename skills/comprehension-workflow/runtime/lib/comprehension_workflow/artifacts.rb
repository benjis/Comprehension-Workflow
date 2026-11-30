# frozen_string_literal: true

require_relative 'artifact_store'
require_relative 'design_index_query'
require_relative 'design_recommendation_query'
require_relative 'focus_context'
require_relative 'implementation_escalation_query'
require_relative 'record_fields'
require_relative 'source_identity'
require_relative 'evidence_checks'
require_relative 'record_checks'
require_relative 'recovery_checks'
require_relative 'command_capture'
require_relative 'workflow_status'
require_relative 'comprehension_capture'
require_relative 'completion_review_state'
require_relative 'target_coverage'

module ComprehensionWorkflow
  # Persists contract records and derives the workflow action from their contents.
  class Artifacts
    include RecordFields

    EVIDENCE_PATH = %r{\Aversions/([^/]+)/(?:implementation|verification)/[1-9]\d*/[^/]+\z}

    attr_reader :store

    # @param project [String] target project directory
    # @param slice_id [String] slice directory identifier
    def initialize(project, slice_id)
      @store = ArtifactStore.new(project, slice_id)
      @checks = RecordChecks.new(store)
      @recovery = RecoveryChecks.new(store, @checks)
      @source = SourceIdentity.new(store)
      @workflow = WorkflowStatus.new(store, @checks, @source, @recovery)
      @comprehension = ComprehensionCapture.new(self)
    end

    # @return [Hash] phase, next action, and relevant paths derived from saved artifacts
    def status = @workflow.status

    # @param record [Hash] metadata for a new slice
    # @return [Hash] the persisted metadata
    def create(record)
      store.synchronize do
        @recovery.validate!
        assert(!store.exist?('slice.json'), 'the slice already exists; use resume')
        save_record('slice.json', record)
      end
    end

    # @return [Hash] verified state of an existing slice
    def resume
      current = status
      assert(current['action'] != 'initialize', 'the slice does not exist; use create')
      current['phase'] == 'complete' ? CompletionReviewState.new(self).resume(current) : @comprehension.resume(current)
    end

    # @param version [String] version of the new draft
    # @param bytes [String] UTF-8 document, saved byte for byte
    # @return [Hash] reference including the computed SHA-256
    def draft(version, bytes)
      path = store.checked_draft_path(version, bytes)
      store.synchronize do
        @recovery.validate!
        authorize_draft(version) unless store.exist?(path)
        store.save(path, bytes)
        store.design(version)
      end
    end

    # @param version [String] any saved version in the slice
    # @param expected_sha256 [String] SHA-256 of the draft being queried
    # @return [Hash] source locations and design identity for the checked draft
    def design_index(version, expected_sha256) = DesignIndexQuery.read(store, @recovery, version, expected_sha256)

    # @param version [String] any saved version with indexable Logical Blocks
    # @param sha [String] SHA-256 of the draft being queried
    # @param assessments [Hash, nil] optional B3 input for a pending review
    # @return [String] self-contained HTML for the checked draft
    def review_html(version, sha, assessments = nil) = DesignIndexQuery.html(self, @recovery, version, sha, assessments)

    # @param input [Hash] checked design identity and one assessment entry per block
    # @return [Hash] read-only recommendation result for the specified draft
    # @raise [ArtifactError] if the design, assessments, or effective policy cannot be used
    def design_recommendations(input) = DesignRecommendationQuery.read(self, input)

    # @param input [Hash] B3 assessments for a saved review with a frozen Policy
    # @return [FocusContext] checked typed targets and their recommendation basis
    def focus_context(input) = FocusContext.read(self, input)

    # @param version [String] version pending a review decision
    # @param sha [String] digest of the draft being rendered
    # @param input [Hash] B3 assessments for that draft
    # @return [String] offline HTML with typed Focus selectors
    def focus_review_html(version, sha, input) = DesignIndexQuery.focus_html(self, @recovery, version, sha, input)

    # @param input [Hash] approved design identity, current attempt, and candidate findings
    # @return [Hash] read-only escalation result
    # @raise [ArtifactError] if the attempt or its evidence does not match
    def implementation_escalations(input) = ImplementationEscalationQuery.read(self, input)

    # @param version [String] saved design version
    # @param expected_sha256 [String] SHA-256 of that draft
    # @return [Hash] checked effective Policy and its provenance
    def policy_for_design(version, digest) = PolicySnapshot.for_design(store, @checks, @recovery, version, digest)

    # @param version [String] current design version
    # @return [Hash] saved review containing the exact design reference
    def review(version)
      store.synchronize do
        @recovery.validate!
        path = "versions/#{version}/review.json"
        current_version(version)
        return @checks.check(path) if store.exist?(path)

        assert(status['action'] == 'present', 'the draft is not ready for review')
        record = { 'design' => store.design(version), 'prepared_at' => now }
        record['policy_snapshot'] = PolicySnapshot.new(store).prepare(record.fetch('design'))
        previous = previous_design_record
        record['supersedes'] = previous if previous
        save_record(path, record)
      end
    end

    # @param version [String] version actually presented
    # @param digest [String] SHA-256 from that presentation's review record
    # @param choice [String] explicit approve or reject
    # @param response [Hash] the actual human response and any rejection reason
    # @return [Hash] the persisted decision
    def decision(version, digest, choice, response)
      store.synchronize do
        @recovery.validate!
        current_version(version)
        review_path = "versions/#{version}/review.json"
        review = @checks.check(review_path)
        assert(review.dig('design', 'sha256') == digest, 'presented SHA-256 does not match the pending review')
        path = "versions/#{version}/decision.json"
        record = decision_record(review, review_path, choice, response)
        return previous_decision(path, record) if store.exist?(path)

        assert(status['action'] == 'decide', 'the design is not pending a decision')
        yield @checks.check(path, candidate: record) if block_given?
        save_record(path, record)
      end
    end

    # @param path [String] contract JSON path relative to the slice
    # @param record [Hash] actual artifact content
    # @return [Hash] the validated record read back from disk
    # @param options [Hash] set :finalize_comprehension to check coverage even without capture revisions
    def write(path, record, options = {})
      return create(record) if path == 'slice.json'

      return record.tap { resume } if path == 'completion.json' && store.exist?(path) && store.record(path) == record

      store.synchronize do
        @recovery.validate!
        kind = @checks.type(path)
        assert(!%w[review decision policy-snapshot focus-bases focus-selections].include?(kind),
               'use the dedicated review, decision or Focus command')
        previous = store.record(path) if store.exist?(path)
        return @checks.check(path).tap { @recovery.remember(path) } if @comprehension.same_record?(previous, record)

        replace = replace_record?(path, kind, previous, record)
        authorize_write(path, kind, record, replace)
        record = @comprehension.prepare(path, record, explicit: options[:finalize_comprehension])
        save_record(path, record, replace: replace)
      end
    end

    # @param path [String] supplemental evidence path relative to the slice
    # @param bytes [String] evidence bytes to preserve
    # @return [Hash] evidence path and hash
    def evidence(path, bytes)
      store.synchronize do
        @recovery.validate!
        match = EVIDENCE_PATH.match(path)
        assert(match && !path.end_with?('.run.json'), 'expected an attempt evidence path')
        store.design(match[1])
        store.save(path, bytes)
        { 'path' => path, 'sha256' => Digest::SHA256.hexdigest(store.read(path)) }
      end
    end

    private

    def authorize_draft(version)
      current = status
      assert(!%w[complete blocked].include?(current['phase']), 'cannot draft a new version in this phase')
      assert(current['action'] != 'initialize', 'save slice.json before creating a draft')
      prior = current['version']
      return assert(version == 'v1.0', 'the initial version must be v1.0') unless prior

      assert(%w[draft revise present decide].include?(current['action']),
             'a new draft requires a pending design, rejection, or recorded defect')
      major, minor = version.delete_prefix('v').split('.').map(&:to_i)
      previous_major, previous_minor = prior.delete_prefix('v').split('.').map(&:to_i)
      next_major = major == previous_major + 1 && minor.zero?
      editorial = major == previous_major && minor == previous_minor + 1
      assert(next_major || (editorial && current['action'] != 'revise'), 'invalid next design version')
    end

    def previous_design_record
      preceding = store.versions[-2]
      return unless preceding

      %w[design-defect.json decision.json review.json draft.md].map { |name| "versions/#{preceding}/#{name}" }
                                                               .find { |path| store.exist?(path) }
    end

    def current_version(version)
      assert(ArtifactStore::VERSION.match?(version) && store.versions.last == version,
             'expected the current design version')
    end

    def decision_record(review, review_path, choice, response)
      PolicySnapshot.check_decision(review, object(response))
      details = response.slice('human_response', 'reason', 'policy_sha256')
      details.merge('design' => review['design'], 'review' => review_path, 'decision' => choice, 'recorded_at' => now)
    end

    def previous_decision(path, record)
      previous = @checks.check(path)
      assert(previous.except('recorded_at') == record.except('recorded_at'), 'the saved decision cannot be changed')
      previous
    end

    def replace_record?(path, kind, previous, record)
      return false unless previous

      permitted = case kind
                  when 'clarifications' then !previous.key?('answer') && previous == record.except('answer')
                  when 'test-plans' then previous['prepared_at'].nil? && stable_plan?(previous, record)
                  when 'implementation' then previous['status'] == 'in_progress' && stable_attempt?(previous, record)
                  when 'block'
                    previous['resolved_at'].nil? && record['resolved_at'] &&
                    previous.except('resolved_at') == record.except('resolved_at', 'resolution')
                  else false
                  end
      assert(permitted, "#{path}: existing artifact would be overwritten")
      true
    end

    def stable_plan?(previous, record)
      previous.except('cases', 'prepared_at') == record.except('cases', 'prepared_at') &&
        previous['cases'].map { |entry| entry.except('tests', 'gap') } ==
          items(record, 'cases').map { |entry| object(entry).except('tests', 'gap') }
    end

    def stable_attempt?(previous, record)
      fields = %w[design approval started_at responds_to]
      fields += %w[requirements test_plan] unless previous.key?('responds_to')
      previous.slice(*fields) == record.slice(*fields) && record['status'] == 'ready_for_verification'
    end

    def authorize_write(path, kind, record, replace)
      current = kind == 'block' ? nil : status
      assert(current.nil? || current['phase'] != 'complete', 'the completed slice is closed')
      return authorize_block(path, replace) if kind == 'block'
      return authorize_completion(current, record) if kind == 'completion'

      current_version(path.split('/')[1])
      unless kind == 'design-defect'
        assert(current['phase'] != 'blocked',
               'resolve the block before writing phase records')
      end
      append_position(path) if !replace && File.basename(path).match?(/\A\d+\.json\z/)
      authorize_phase_write(kind, current, record, replace)
    end

    def authorize_block(path, replace)
      assert(!store.exist?('completion.json'), 'the completed slice is closed')
      @checks.check('slice.json')
      append_position(path) unless replace
    end

    def append_position(path)
      directory = File.dirname(path)
      last = store.numbered(directory).last
      number = last ? File.basename(last).to_i + 1 : 1
      assert(path == "#{directory}/#{number}.json", "expected the next record: #{directory}/#{number}.json")
    end

    def authorize_phase_write(kind, current, record, replace)
      action = current.fetch('action')
      case kind
      when 'clarifications' then assert(action == 'decide', 'the design is not pending a decision')
      when 'requirements', 'test-plans' then authorize_preparation(kind, current, record, replace)
      when 'implementation' then authorize_implementation(current, record, replace)
      when 'verification' then authorize_verification(current, record)
      when 'design-defect' then authorize_defect(current)
      end
    end

    def authorize_preparation(kind, current, record, replace)
      action = current.fetch('action')
      running_repair = action == 'resume_attempt' && store.record(current['implementation']).key?('responds_to')
      permitted = kind == 'requirements' ? %w[extract prepare implement] : %w[prepare implement]
      assert(permitted.include?(action) || running_repair, 'artifact does not belong to the current preparation step')
      return if kind == 'requirements'

      assert(replace || record['prepared_at'].nil?, 'save test intents before marking the plan prepared')
      latest = store.numbered("versions/#{current['version']}/requirements").last
      assert(record['requirements'] == latest, 'test plans must use the current requirements')
    end

    def authorize_implementation(current, record, replace)
      action = current.fetch('action')
      actions = %w[implement repair repair_after_block refresh_candidate resume_attempt]
      assert(actions.include?(action), 'implementation is not the next step')
      assert(replace == true || (!replace && record['status'] == 'in_progress' && action != 'resume_attempt'),
             'save an in-progress attempt before marking it ready')
      requirements, plan = @workflow.current_inputs("versions/#{current['version']}")
      assert(record['requirements'] == requirements && record['test_plan'] == plan,
             'use the latest requirements and test plan')
      authorize_repair(current, record) if %w[repair repair_after_block].include?(action)
      return unless record['status'] == 'ready_for_verification'

      assert(@source.current?(record['source']), 'workspace does not match the candidate source')
    end

    def authorize_repair(current, record)
      response = object(record['responds_to'])
      assert(response['report'] == current['verification'], 'repair must respond to the current report')
      assert(response['block_resolution'] == current['block_resolution'],
             'repair must match any saved block resolution')
    end

    def authorize_verification(current, record)
      assert(%w[verify record_completion].include?(current['action']), 'independent verification is not the next step')
      assert(record['implementation'] == current['implementation'],
             'verification must cover the current implementation')
      assert(@source.current?(record['source']), 'workspace does not match the verified source')
    end

    def authorize_defect(current)
      permitted = %w[requirement_extraction test_preparation implementation verification]
      assert(permitted.include?(current['phase']) || current['action'] == 'record_defect',
             'this phase cannot record a Design Defect')
    end

    def authorize_completion(current, record)
      assert(current['action'] == 'record_completion', 'a current conformant verification is required')
      assert(record['verification'] == current['verification'], 'use the current verification report')
    end

    def save_record(path, record, replace: false)
      @checks.check(path, candidate: record, live: true)
      TargetCoverage.validate_report!(self, path, record) if @checks.type(path) == 'verification'
      store.save(path, "#{JSON.pretty_generate(record)}\n", replace: replace)
      @recovery.remember(path)
      @checks.check(path, live: true)
    end

    def now = Time.now.utc.iso8601
  end
end
