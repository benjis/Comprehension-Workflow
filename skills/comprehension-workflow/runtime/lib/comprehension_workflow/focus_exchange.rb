# frozen_string_literal: true

require_relative 'focus_records'

module ComprehensionWorkflow
  # Prepares, accepts, and reads Focus without publishing a Design decision.
  class FocusExchange
    include RecordFields

    # @param artifacts [Artifacts] target slice and Workflow state
    def initialize(artifacts)
      @artifacts = artifacts
      @store = artifacts.store
      @checks = RecordChecks.new(@store)
      @recovery = RecoveryChecks.new(@store, @checks)
      @records = FocusRecords.new(@store)
    end

    # @param version [String] pending design version
    # @param digest [String] SHA-256 of that draft
    # @param assessments [Hash] B3 assessments to persist
    # @return [String] offline HTML rendered from the saved Basis
    def prepare(version, digest, assessments)
      @store.synchronize do
        design = pending_design(version, digest)
        context = @records.context(design, assessments)
        path = prepare_basis(context, assessments)
        render_basis(path, design)
      end
    end

    # @param version [String] pending design version
    # @param digest [String] SHA-256 of that draft
    # @param submission_enabled [Boolean] whether this HTML will be served by the review command
    # @return [String] HTML using the current persisted Basis
    # @yieldparam identity [Hash] trusted identity used to render this session
    def render(version, digest, submission_enabled: false, &)
      @store.synchronize do
        design = pending_design(version, digest)
        path = @store.numbered("#{base_for(design)}/focus-bases").last
        assert(path, 'Prepare a Focus Basis with prepare-focus-review first')
        render_basis(path, design, submission_enabled:, &)
      end
    end

    # @param input [Hash] browser exchange
    # @param replace [String, nil] expected canonical digest of the current Selection
    # @return [Hash] accepted record path and data
    def import(input, replace: nil)
      @records.exchange(input)
      reference = object(input.fetch('design'))
      @store.synchronize do
        design = pending_design(reference['version'], reference['sha256'])
        assert(design == reference, 'Focus exchange Design Identity does not match')
        base = base_for(design)
        path = @store.numbered("#{base}/focus-bases").last
        assert(path, 'Prepare a Focus Basis with prepare-focus-review first')
        resolved = @records.basis(@records.read(path)).resolve(input.except('schema_version'))
        payload = input.merge('overrides' => resolved.fetch('overrides'))
        accept_selection(base, path, payload, replace)
      end
    end

    # @param version [String] requested saved design version
    # @param digest [String] exact SHA-256 for that draft
    # @return [Hash] Selection status and effective Focus when the current Basis has a Selection
    def read(version, digest)
      @recovery.validate!
      design = checked_design(version, digest)
      base = base_for(design)
      basis_path = @store.numbered("#{base}/focus-bases").last
      selection_path = @store.numbered("#{base}/focus-selections").last
      result = { 'design' => design, 'active_basis' => basis_reference(basis_path), 'effective_focus' => nil }
      return result.merge('state' => 'no_selection', 'selection' => nil) unless selection_path

      result.merge(selection_result(base, basis_path, selection_path))
    end

    private

    def checked_design(version, digest)
      assert(version.is_a?(String) && ArtifactStore::VERSION.match?(version), 'Invalid design version')
      design = @store.design(version)
      assert(design['sha256'] == digest, 'Focus Design SHA-256 does not match the saved draft')
      design
    end

    def pending_design(version, digest)
      current = @artifacts.status
      assert(current.values_at('phase', 'action', 'version') == ['design_review', 'decide', version],
             'Focus writes require the current design to be pending a decision')
      checked_design(version, digest)
    end

    def base_for(design) = "versions/#{design.fetch('version')}"

    def prepare_basis(context, assessments)
      identity = context.to_h.slice(*FocusRecords::IDENTITY_FIELDS)
      directory = "#{base_for(identity.fetch('design'))}/focus-bases"
      paths = @store.numbered(directory)
      saved = paths.find { |path| @records.read(path)['basis_sha256'] == identity['basis_sha256'] }
      if saved
        assert(saved == paths.last, 'This Focus Basis is inactive; prepare a new recommendation basis')
        @recovery.remember(saved)
        return saved
      end

      record = identity.merge('schema_version' => FocusRecords::VERSION, 'assessments' => assessments,
                              'recorded_at' => Time.now.utc.iso8601)
      publish(directory, record)
    end

    def render_basis(path, design, submission_enabled: false)
      context = @records.basis(@records.read(path))
      yield context.to_h.slice(*FocusRecords::IDENTITY_FIELDS) if block_given?
      overrides = current_overrides(path, design) if submission_enabled
      DesignIndexQuery.render_prepared_focus(@store, design, context, submission_enabled:, overrides:)
    end

    def current_overrides(basis_path, design)
      path = @store.numbered("#{base_for(design)}/focus-selections").last
      return unless path

      record = @records.read(path)
      record.fetch('overrides') if record.fetch('basis') == basis_path
    end

    def accept_selection(base, basis_path, payload, replace)
      directory = "#{base}/focus-selections"
      path = @store.numbered(directory).last
      previous = @records.read(path) if path
      current = previous if previous && previous['basis'] == basis_path
      digest = PolicySnapshot.digest(payload)
      assert(replace.nil? || (current && current['selection_sha256'] == replace),
             'Expected Selection digest does not match the current Selection')
      if current && current['selection_sha256'] == digest
        @recovery.remember(path)
        return { 'path' => path, 'record' => current }
      end

      assert(!current || replace, "Focus Selection conflict; use --replace #{current&.fetch('selection_sha256')}")
      record = payload.merge('basis' => basis_path, 'selection_sha256' => digest, 'recorded_at' => Time.now.utc.iso8601)
      { 'path' => publish(directory, record), 'record' => record }
    end

    def publish(directory, record)
      path = "#{directory}/#{@store.numbered(directory).length + 1}.json"
      @checks.check(path, candidate: record)
      @store.save(path, "#{JSON.pretty_generate(record)}\n")
      @recovery.remember(path)
      path
    end

    def basis_reference(path)
      return unless path

      @records.read(path).slice('policy_sha256', 'basis_sha256').merge('path' => path)
    end

    def selection_result(base, basis_path, selection_path)
      record = @records.read(selection_path)
      selection = { 'path' => selection_path, 'record' => record }
      return { 'state' => 'stale', 'selection' => selection } unless record['basis'] == basis_path

      resolved = @records.selection(record, base)
      state = record.fetch('overrides').empty? ? 'empty_overrides' : 'current'
      { 'state' => state, 'selection' => selection, 'effective_focus' => resolved.fetch('effective_focus') }
    end
  end
end
