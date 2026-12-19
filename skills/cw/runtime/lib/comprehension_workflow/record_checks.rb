# frozen_string_literal: true

require_relative 'design/decision_checks'

module ComprehensionWorkflow
  # Checks the structure and cross-record links for each artifact type.
  class RecordChecks
    include RecordFields

    VERSION_RECORD = %r{
      \Aversions/([^/]+)/
      (?:(decision|design-defect)\.json|
      (requirements|test-plans|implementation|verification)/([1-9]\d*)\.json)\z
    }x
    BLOCK_RECORD = %r{\Ablocks/[1-9]\d*\.json\z}
    FIELDS = {
      'decision' => %w[design supersedes decision human_response overall_feedback recorded_at],
      'implementation' => %w[design approval requirements test_plan status responds_to refines
                             recorded_at changes summary structural_decisions test_runs source],
      'verification' => %w[design approval requirements test_plan implementation source verifier recorded_at
                           environment design_review test_runs checks requirements_results findings follow_up result],
      'completion' => %w[status completed_at design approval requirements test_plan implementation verification]
    }.freeze

    # @param store [ArtifactStore] source of documents and artifact paths
    def initialize(store)
      @store = store
      @source = Implementation::SourceIdentity.new(store)
      @evidence = Implementation::EvidenceChecks.new(store)
    end

    # @param path [String] relative path of a supported JSON artifact
    # @return [String] contract record type
    def type(path)
      return 'slice' if path == 'slice.json'
      return 'completion' if path == 'completion.json'
      return 'block' if BLOCK_RECORD.match?(path)

      match = version_match(path)
      match[2] || match[3]
    end

    # @param path [String] artifact path within the slice
    # @param candidate [Hash, nil] proposed record, or nil to check the stored record
    # @param live [Boolean] whether referenced test files must exist in the current workspace
    # @return [Hash] validated record
    def check(path, candidate: nil, live: false)
      record = object(candidate || @store.record(path))
      kind = type(path)
      unknown = record.keys - FIELDS.fetch(kind, record.keys)
      assert(unknown.empty?, "unsupported fields: #{unknown.join(', ')}")
      case kind
      when 'slice' then check_slice(record)
      when 'block' then check_block(record)
      when 'completion' then check_completion(record, live)
      else check_version_record(path, record, live)
      end
      record
    rescue ArtifactError => e
      raise ArtifactError, "#{path}: #{e.message}"
    end

    private

    def version_match(path)
      match = VERSION_RECORD.match(path)
      assert(match && ArtifactStore::VERSION.match?(match[1]), 'unsupported artifact record path')
      match
    end

    def check_slice(record)
      assert(record['slice_id'] == @store.slice_id, 'slice_id does not match the directory')
      %w[title goal scope].each { |key| text(record, key) }
      timestamp(record, 'created_at')
    end

    def check_version_record(path, record, live)
      match = version_match(path)
      base = "versions/#{match[1]}"
      assert(record['design'] == @store.design(match[1]), 'design reference or SHA-256 does not match the saved draft')
      case match[2] || match[3]
      when 'decision' then check_decision(record, base)
      when 'requirements' then check_requirements(record, base, match[4].to_i)
      when 'test-plans' then check_plan(record, base, match[4].to_i, live)
      when 'implementation' then check_implementation(record, base, match[4].to_i, live)
      when 'verification' then check_verification(record, base, match[4].to_i, live)
      when 'design-defect' then check_defect(record, base)
      end
    end

    def check_decision(record, base)
      Design::DecisionChecks.new(@store).validate(record, base)
    end

    def approved(record, base)
      assert(record['approval'] == "#{base}/decision.json", 'approval must reference the decision for this version')
      assert(check(record['approval'])['decision'] == 'approve', 'the design does not have an approval')
    end

    def check_requirements(record, base, number)
      approved(record, base)
      timestamp(record, 'recorded_at')
      revision(record, "#{base}/requirements", number)
      entries = items(record, 'requirements')
      unique_ids(entries)
      entries.each do |entry|
        %w[description design_location].each { |key| text(entry, key) }
      end
    end

    def check_plan(record, base, number, live)
      approved(record, base)
      revision(record, "#{base}/test-plans", number)
      timestamp(record, 'intents_recorded_at')
      timestamp(record, 'prepared_at')
      requirements = linked(record, 'requirements', "#{base}/requirements")
      required_ids = requirements.fetch('requirements').map { |entry| entry.fetch('id') }
      cases = items(record, 'cases')
      unique_ids(cases)
      covered = cases.flat_map { |entry| check_case(entry, required_ids, live) }
      assert((required_ids - covered).empty?, 'every requirement needs a test intent')
    end

    def check_case(entry, required_ids, live)
      ids = known_ids(entry, 'requirement_ids', required_ids)
      assert(!ids.empty?, 'a test intent must reference at least one requirement')
      text(entry, 'intent')
      tests = items(entry, 'tests')
      tests.each { |test| check_test(test, live) }
      gap = entry['gap']
      %w[reason planned_check].each { |key| text(object(gap), key) } unless gap.nil?
      assert(!tests.empty? || gap, 'a prepared test intent needs a test or an explicit gap')
      ids
    end

    def check_test(entry, live)
      relative = text(object(entry), 'path')
      filename = @store.project_path(relative)
      assert(!live || File.file?(filename), "test file is missing: #{relative}")
      text(entry, 'case')
    end

    def check_implementation(record, base, number, live)
      approved(record, base)
      linked(record, 'requirements', "#{base}/requirements")
      plan = linked(record, 'test_plan', "#{base}/test-plans", live: live)
      assert(plan['prepared_at'] && plan['requirements'] == record['requirements'],
             'a matching prepared test plan is required')
      check_repair(record, base, number) if record.key?('responds_to')
      enum(record, 'status', %w[ready_for_verification])

      timestamp(record, 'recorded_at')
      text(record, 'summary')
      check_structural_decisions(record) if record.key?('structural_decisions')
      items(record, 'changes').each { |path| @store.project_path(path) }
      directory = "#{base}/implementation/#{number}"
      binding = { 'source' => record['source'], 'implementation' => "#{directory}.json" }
      @evidence.runs(items(record, 'test_runs'), directory, binding)
      @source.validate!(record['source'])
      check_test_scope(plan, record['source'], live)
    end

    def check_structural_decisions(record)
      items(record, 'structural_decisions').each do |entry|
        if entry.is_a?(String)
          assert(!entry.strip.empty?, 'structural_decisions: expected nonempty text')
        elsif entry.is_a?(Hash)
          assert(!entry.empty?, 'structural_decisions: expected nonempty object')
          entry.each_key { |key| text(entry, key) }
        else
          raise ArtifactError, 'structural_decisions: expected strings or objects'
        end
      end
    end

    def check_test_scope(plan, source, live)
      plan.fetch('cases').flat_map { |entry| entry.fetch('tests') }.map { |test| test.fetch('path') }.each do |path|
        assert(@source.covers_path?(source.fetch('scope'), path),
               "test is outside of the candidate source scope: #{path}")
        assert(!live || source['kind'] != 'git_commit' || @source.includes_file?(source, path),
               "test is missing from the candidate commit: #{path}")
      end
    end

    def check_repair(record, base, number)
      response = object(record['responds_to'])
      report_path = numbered_reference(response, 'report', "#{base}/verification")
      report = @store.record(report_path)
      previous = numbered_reference(report, 'implementation', "#{base}/implementation")
      assert(File.basename(previous, '.json').to_i < number, 'a repair must follow its reported implementation')
      assert(%w[repair_needed unresolved].include?(report['result']),
             'repair report must request repair or be unresolved')
      if response.key?('block_resolution') || report['result'] == 'unresolved'
        check_block_resolution(response,
                               report_path)
      end
      findings = unique_ids(items(report, 'findings'))
      ids = known_ids(response, 'finding_ids', findings)
      assert(!ids.empty?, 'repair must reference a finding')
    end

    def check_block_resolution(response, report_path)
      path = text(response, 'block_resolution')
      assert(BLOCK_RECORD.match?(path), 'block_resolution must reference a block record')
      block = check(path)
      assert(block['resolved_at'] && block['evidence'].include?(report_path),
             'block_resolution must be resolved and reference the triggering report')
    end

    def check_verification(record, base, number, live)
      approved(record, base)
      implementation = linked(record, 'implementation', "#{base}/implementation", live: live)
      assert(implementation['status'] == 'ready_for_verification', 'implementation is not ready')
      %w[requirements test_plan source].each do |key|
        assert(record[key] == implementation[key], "#{key} does not match the checked implementation")
      end
      requirements = linked(record, 'requirements', "#{base}/requirements")
      @evidence.report(record, requirements, base, number, live: live)
    end

    def check_defect(record, base)
      approved(record, base)
      %w[phase design_location reason impact].each { |key| text(record, key) }
      timestamp(record, 'recorded_at')
      items(record, 'evidence').each { |relative| @store.read(relative) }
    end

    def check_block(record)
      assert(record['slice_id'] == @store.slice_id, 'slice_id does not match the directory')
      assert(record.key?('version') && (record['version'].nil? || @store.versions.include?(record['version'])),
             'version must be null or a known design version')
      %w[phase reason needed].each { |key| text(record, key) }
      items(record, 'attempts')
      items(record, 'evidence').each { |relative| @store.read(relative) }
      timestamp(record, 'recorded_at')
      assert(record.key?('resolved_at'), 'resolved_at must be present')
      return if record['resolved_at'].nil?

      timestamp(record, 'resolved_at')
      text(record, 'resolution')
    end

    def check_completion(record, live)
      enum(record, 'status', %w[complete])
      timestamp(record, 'completed_at')
      design = object(record['design'])
      version = text(design, 'version')
      assert(version == @store.versions.last, 'completion must refer to the latest design')
      base = "versions/#{version}"
      approved(record, base)
      verification = linked(record, 'verification', "#{base}/verification", live: live)
      %w[design implementation requirements test_plan].each do |key|
        assert(record[key] == verification[key], "#{key} does not match the final verification")
      end
      assert(verification['result'] == 'conformant', 'the final verification must be conformant')
      assert(record['implementation'] == @store.numbered("#{base}/implementation").last, 'implementation is not latest')
      assert(record['verification'] == @store.numbered("#{base}/verification").last, 'verification is not latest')
      check_build_design(verification)
    end

    def check_build_design(verification)
      assert(@store.exist?('build-design.md'), 'build-design.md is required before completion')
      expected = verification.dig('source', 'commit')
      recorded = @store.read('build-design.md')[/Source Commit[^\r\n]*?\b([0-9a-f]{40}|[0-9a-f]{64})\b/i, 1]
      assert(expected && recorded && expected.casecmp?(recorded),
             'build-design.md Source Commit must match the final verified git_commit')
    end

    def revision(record, directory, number)
      return unless number > 1 || record.key?('supersedes')

      expected = "#{directory}/#{number - 1}.json"
      assert(number > 1 && record['supersedes'] == expected, 'supersedes must reference the preceding revision')
      @store.read(expected)
    end

    def linked(record, key, directory, live: false) = check(numbered_reference(record, key, directory), live: live)

    def numbered_reference(record, key, directory)
      relative = text(record, key)
      assert(%r{\A#{Regexp.escape(directory)}/[1-9]\d*\.json\z}.match?(relative), "#{key}: unexpected record path")
      relative
    end
  end
end
