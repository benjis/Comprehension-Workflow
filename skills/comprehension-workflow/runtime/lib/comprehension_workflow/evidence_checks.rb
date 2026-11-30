# frozen_string_literal: true

module ComprehensionWorkflow
  # Checks recorded command results and each requirement's evidence links.
  class EvidenceChecks
    include RecordFields

    # @param store [ArtifactStore] evidence storage and project paths
    def initialize(store)
      @store = store
      @source_identity = SourceIdentity.new(store)
    end

    # @param entries [Array<Hash>] commands executed during one attempt
    # @param directory [String] artifact directory for the command outputs
    # @param binding [Hash] expected source and implementation reference
    # @param live [Boolean] whether fresh evidence is required
    # @return [Array<String>] IDs of runs with successful, unskipped results
    def runs(entries, directory, binding, live: false)
      unique_ids(entries)
      entries.filter_map do |entry|
        check_run(entry, directory, binding, live)
        entry['id'] if self.class.passing_run?(entry)
      end
    end

    # @param entry [Hash] validated test run
    # @return [Boolean] whether the run supplies positive evidence
    def self.passing_run?(entry)
      entry['exit_code'].zero? && entry['passed'].to_i.positive? &&
        entry['failed']&.zero? && entry['skipped']&.zero?
    end

    # @param record [Hash] saved implementation or verification containing evidence
    # @return [Boolean] whether recorded outcome evidence predates source binding
    def legacy?(record)
      return true if items(record, 'test_runs').any? { |run| !bound?(run) }

      record.fetch('checks', []).any? do |check|
        path = check['evidence']
        path && check['result'] == 'passed' && !bound?(capture_metadata(path))
      end
    end

    # @param record [Hash] independent verification report
    # @param requirements [Hash] exact requirements used during this pass
    # @param base [String] design version directory
    # @param number [Integer] verification pass number
    # @param live [Boolean] whether source references must exist in the current workspace
    # @return [void]
    def report(record, requirements, base, number, live: false)
      %w[verifier environment design_review].each { |key| text(record, key) }
      timestamp(record, 'recorded_at')
      evidence, positive = report_evidence(record, "#{base}/verification/#{number}", live)
      required = requirements.fetch('requirements').map { |entry| entry.fetch('id') }
      all_verified = check_results(record, required, evidence, positive)
      categories = check_findings(record, required, evidence)
      follow_up(record, base, number, evidence, positive)
      validate_outcome(record, categories, all_verified, base, number)
    end

    private

    def check_run(entry, directory, binding, live)
      text(entry, 'command')
      @store.project_path(text(entry, 'cwd'))
      assert(entry['exit_code'].is_a?(Integer) && entry['exit_code'] >= 0, 'exit_code: expected a nonnegative integer')
      check_counts(entry)
      check_output(entry, directory, binding, live)
    end

    def check_counts(entry)
      %w[passed failed skipped].each do |key|
        value = entry[key]
        assert(entry.key?(key) && (value.nil? || (value.is_a?(Integer) && value >= 0)),
               "#{key}: expected a nonnegative integer or null")
      end
      text(entry, 'counts_note') if entry.values_at('passed', 'failed', 'skipped').any?(&:nil?)
    end

    def check_output(entry, directory, binding, live)
      output = text(entry, 'output')
      assert(output.start_with?("#{directory}/"), 'command output belongs to another attempt')
      bytes = @store.read(output)
      if entry.key?('output_sha256')
        assert(entry['output_sha256'] == Digest::SHA256.hexdigest(bytes), 'command output SHA-256 changed')
      end
      captured = capture_metadata(output)
      assert(!captured || captured == entry, 'command result does not match captured metadata')
      return unless live || entry.key?('source')

      assert(bound?(captured), 'capture has no source binding; run the command again for this candidate')
      assert(entry.slice('source', 'implementation') == binding, 'evidence source or implementation candidate mismatch')
    end

    def capture_metadata(output)
      path = "#{output}.run.json"
      @store.record(path) if @store.exist?(path)
    end

    def bound?(entry)
      entry.is_a?(Hash) && entry['source'].is_a?(Hash) && entry['implementation'].is_a?(String) &&
        %w[execution_sha256 output_sha256].all? { |key| ArtifactStore::DIGEST.match?(entry[key].to_s) }
    end

    def report_evidence(record, directory, live)
      test_runs = items(record, 'test_runs')
      checks = items(record, 'checks')
      ids = unique_ids(test_runs + checks)
      binding = record.slice('source', 'implementation')
      positive = runs(test_runs, directory, binding, live: live)
      checks.each do |check|
        positive << check['id'] if validate_check(check, directory, binding, live) == 'passed'
      end
      [ids, positive]
    end

    def validate_check(check, directory, binding, live)
      text(check, 'description')
      result = enum(check, 'result', %w[passed failed inconclusive])
      if check.key?('evidence')
        check_evidence_file(text(check, 'evidence'), directory, binding, result, live)
      else
        check_source_location(object(check['source_location']), binding.fetch('source'), live)
      end
      result
    end

    def check_evidence_file(path, directory, binding, result, live)
      @store.read(path)
      capture = capture_metadata(path)
      return unless bound?(capture) || (live && (capture || result == 'passed'))

      assert(bound?(capture) && capture['output'] == path, 'passing file evidence requires a source-bound capture')
      check_run(capture, directory, binding, true)
      return unless result == 'passed'

      assert(capture['exit_code'].zero? && capture['skipped'].to_i.zero? && capture['failed'].to_i.zero?,
             'a failed or skipped capture cannot support a passing check')
    end

    def check_source_location(location, source, live)
      relative = text(location, 'path')
      path = @store.project_path(relative)
      line = location['line']
      assert(line.nil? || (line.is_a?(Integer) && line.positive?), 'source location line must be positive')
      return unless live

      assert(File.file?(path), 'source location file is missing')
      assert(@source_identity.includes_file?(source, relative),
             'source location is outside the checked candidate scope')
    end

    def check_results(record, required, evidence, positive)
      results = items(record, 'requirements_results')
      ids = unique_ids(results, 'requirement_id')
      assert(ids.sort == required.sort, 'every requirement needs exactly one verification result')
      statuses = results.map do |entry|
        text(entry, 'summary')
        links = known_ids(entry, 'evidence_ids', evidence)
        status = enum(entry, 'status', %w[verified failed unverified])
        if status == 'verified'
          assert(links.intersect?(positive), "#{entry['requirement_id']}: verified status requires passing evidence")
        end
        status
      end
      statuses.all? { |status| status == 'verified' }
    end

    def check_findings(record, required, evidence)
      findings = items(record, 'findings')
      unique_ids(findings)
      findings.map do |finding|
        text(finding, 'description')
        ids = finding.key?('requirement_ids') ? known_ids(finding, 'requirement_ids', required) : []
        text(finding, 'design_location') if ids.empty?
        known_ids(finding, 'evidence_ids', evidence)
        enum(finding, 'category', %w[implementation_drift verification_gap design_defect unresolved])
      end
    end

    def follow_up(record, base, number, evidence, positive)
      items(record, 'follow_up').each do |entry|
        entry = object(entry)
        report = text(entry, 'report')
        match = %r{\A#{Regexp.escape(base)}/verification/([1-9]\d*)\.json\z}.match(report)
        assert(match && match[1].to_i < number, 'follow_up must reference an earlier verification of this design')
        finding = text(entry, 'finding_id')
        assert(items(@store.record(report), 'findings').any? { |item| item['id'] == finding },
               'follow_up refers to an unknown finding')
        check_repair_link(entry, base, report, finding)
        links = known_ids(entry, 'evidence_ids', evidence)
        if enum(entry, 'status', %w[resolved open]) == 'resolved'
          assert(links.intersect?(positive), 'resolved finding requires fresh passing evidence')
        end
      end
    end

    def check_repair_link(entry, base, report, finding)
      path = text(entry, 'repair')
      assert(%r{\A#{Regexp.escape(base)}/implementation/[1-9]\d*\.json\z}.match?(path),
             'follow_up must reference a repair attempt for this design')
      repair = @store.record(path)
      trigger = object(repair['responds_to'])
      assert(repair['status'] == 'ready_for_verification' && trigger['report'] == report &&
             items(trigger, 'finding_ids').include?(finding), 'repair does not resolve the referenced finding')
    end

    def validate_outcome(record, categories, verified, base, number)
      result = enum(record, 'result', %w[conformant repair_needed design_defect unresolved])
      expected = if categories.include?('design_defect')
                   'design_defect'
                 elsif categories.include?('unresolved')
                   'unresolved'
                 elsif categories.any?
                   'repair_needed'
                 else
                   'conformant'
                 end
      assert(result == expected, 'result does not match the findings')
      return unless result == 'conformant'

      assert(verified, 'conformant verification requires all requirements to be verified')
      assert(pending_findings(record, base, number).empty?, 'earlier findings still need a resolved follow-up')
    end

    def pending_findings(record, base, number)
      pending = {}
      earlier = @store.numbered("#{base}/verification").select { |path| File.basename(path, '.json').to_i < number }
      earlier.each do |path|
        previous = @store.record(path)
        items(previous, 'findings').each { |finding| pending[[path, finding.fetch('id')]] = true }
        apply_follow_ups(pending, previous)
      end
      apply_follow_ups(pending, record)
      pending
    end

    def apply_follow_ups(pending, record)
      items(record, 'follow_up').each do |entry|
        key = entry.values_at('report', 'finding_id')
        entry['status'] == 'resolved' ? pending.delete(key) : pending[key] = true
      end
    end
  end
end
