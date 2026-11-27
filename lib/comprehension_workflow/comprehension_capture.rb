# frozen_string_literal: true

require_relative 'code_aligned_explanation'
require_relative 'focus_exchange'
require_relative 'comprehension_finalization'
require_relative 'implementation_discoveries'

module ComprehensionWorkflow
  # Captures one reviewed target at a time and reconciles its sources on resume.
  class ComprehensionCapture
    include RecordFields

    FIELDS = CodeAlignedExplanation::FIELDS
    DIRECTORY = 'comprehension-captures'
    ATTEMPT_PATH = %r{\Aversions/v[1-9]\d*\.(?:0|[1-9]\d*)/implementation/[1-9]\d*\.json\z}
    ENTRY_FIELDS = (FIELDS + %w[level source_ranges overview notes example evidence]).freeze

    # @param artifacts [Artifacts] target workflow slice
    def initialize(artifacts)
      @artifacts = artifacts
      @store = artifacts.store
      @discoveries = ImplementationDiscoveries.new(artifacts)
    end

    # @param path [String] current in-progress Attempt path
    # @param entry [Hash] target identity, depth, source ranges, overview, notes, and optional example and evidence
    # @return [Hash] saved revision path and record
    def save(path, entry)
      assert((object(entry).keys - ENTRY_FIELDS).empty?, 'Unknown field in comprehension capture')
      @store.synchronize do
        attempt, focus = context(path)
        goal = goals(focus).find { |target| target.values_at(*FIELDS) == entry.values_at(*FIELDS) }
        assert(goal, 'Capture must name a requested Focus Target')
        model(path, attempt, focus).check_capture(goal, entry)
        snapshots = revisions(path, focus)
        prior = snapshots[goal.values_at(*FIELDS)]
        return remember(prior) if prior && prior.dig('record', 'entry') == entry

        publish(path, focus, goal, entry)
      end
    end

    # @param path [String] current in-progress Attempt path
    # @return [Hash] Focus state and the latest saved entries, including missing or stale targets
    def progress(path)
      attempt, focus = context(path)
      { 'implementation' => path, 'focus_state' => focus.fetch('state'),
        'targets' => reconcile(path, attempt, focus) }
    end

    # @param state [Hash] existing workflow status
    # @return [Hash] status with capture progress for a resumed implementation
    def resume(state)
      return state unless state['action'] == 'resume_attempt'

      state.merge('comprehension_progress' => progress(state.fetch('implementation')))
    end

    # @param path [String] current Attempt path
    # @param candidate [Hash] proposed ready Attempt
    # @param explicit [Boolean] finalize even if no incremental revisions were saved
    # @return [Hash] candidate with its generated artifacts, when capture is used
    def prepare(path, candidate, explicit:)
      return candidate unless ATTEMPT_PATH.match?(path) && candidate['status'] == 'ready_for_verification'
      return candidate unless explicit || @discoveries.any?(path) || @store.numbered(directory(path)).any?

      attempt, focus = context(path)
      return candidate unless focus['effective_focus']

      rows = reconcile(path, attempt, focus)
      ComprehensionFinalization.new(@store, path, candidate, focus).attach(rows)
    end

    # @param previous [Hash] persisted Attempt
    # @param candidate [Hash] retried input before generated artifacts are attached
    # @return [Boolean] whether the D2 ready Attempt already exists
    def same_record?(previous, candidate)
      return true if previous == candidate

      explanation = previous&.fetch('comprehension', nil)
      explanation.is_a?(Hash) && explanation['capture'] && !candidate.key?('comprehension') &&
        previous.except('comprehension') == candidate
    end

    private

    def context(path)
      state = @artifacts.status
      assert(state['action'] == 'resume_attempt' && state['implementation'] == path && path,
             'Comprehension capture requires the current in-progress Attempt')
      attempt = @store.record(path)
      focus = FocusExchange.new(@artifacts).read(*attempt.fetch('design').values_at('version', 'sha256'))
      [attempt, @discoveries.extend_focus(path, focus)]
    end

    def goals(focus)
      Array(focus['effective_focus']).select { |target| CodeAlignedExplanation::LEVELS.include?(target['level']) }
    end

    def directory(path) = "#{path.delete_suffix('.json')}/#{DIRECTORY}"

    def model(path, attempt, focus)
      CodeAlignedExplanation.new(@store, path, attempt.except('source'), focus, nil)
    end

    def reconcile(path, attempt, focus)
      snapshots = revisions(path, focus)
      validator = model(path, attempt, focus)
      goals(focus).map { |goal| reconcile_target(goal, snapshots[goal.values_at(*FIELDS)], validator) }
    end

    def reconcile_target(goal, revision, validator)
      row = goal.slice(*FIELDS, 'level', 'title', 'comparison', 'related', 'discovery')
      return row.merge('status' => 'missing', 'gap' => 'No capture saved for this Focus Target') unless revision

      entry = revision.fetch('record').fetch('entry')
      row = row.merge('capture' => revision.fetch('path'), 'entry' => entry)
      content = validator.check_capture(goal, entry)
      row.merge(content.slice('design_text', 'related'), 'status' => 'current')
    rescue ArtifactError => e
      row.merge('status' => 'needs_reconciliation', 'gap' => e.message)
    end

    def revisions(path, focus)
      @store.numbered(directory(path)).each_with_object({}) do |relative, latest|
        record = @store.record(relative, object_class: UniqueJsonObject)
        assert(record['schema_version'].eql?(1) && record['implementation'] == path &&
               record['design'] == focus['design'] && record['selection_sha256'] == selection_digest(focus),
               "#{relative}: capture does not match the Attempt, Design or Focus Selection")
        key = object(record['entry']).values_at(*FIELDS)
        assert(goals(focus).any? { |goal| goal.values_at(*FIELDS) == key }, "#{relative}: unknown capture target")
        latest[key] = { 'path' => relative, 'record' => record }
      end
    end

    def publish(path, focus, goal, entry)
      dir = directory(path)
      relative = "#{dir}/#{@store.numbered(dir).length + 1}.json"
      record = {
        'schema_version' => 1, 'implementation' => path, 'design' => focus.fetch('design'),
        'selection_sha256' => selection_digest(focus), 'recorded_at' => Time.now.utc.iso8601,
        'entry' => entry.merge(goal.slice(*FIELDS, 'level'))
      }
      @store.save(relative, "#{JSON.pretty_generate(record)}\n")
      remember('path' => relative, 'record' => record)
    end

    def remember(revision)
      RecoveryChecks.new(@store, RecordChecks.new(@store)).remember(revision.fetch('path'))
      revision
    end

    def selection_digest(focus) = focus.dig('selection', 'record', 'selection_sha256')
  end
end
