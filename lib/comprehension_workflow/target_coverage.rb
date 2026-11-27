# frozen_string_literal: true

require_relative 'code_aligned_explanation'

module ComprehensionWorkflow
  # Checks independent per-target behavior evidence separately from explanation delivery.
  class TargetCoverage
    include RecordFields

    FIELDS = CodeAlignedExplanation::FIELDS
    STATES = %w[directly_tested verified_another_way uncovered].freeze
    CASE_PREFIX = 'CW_TEST_CASE '

    # @param artifacts [Artifacts] current workflow slice
    # @param path [String] path where the checked verification report will be saved
    # @param report [Hash] checked report before publication
    # @return [void] reject unsupported or unsubstantiated coverage claims
    def self.validate_report!(artifacts, path, report)
      return unless report.key?('target_coverage')

      attempt = report.fetch('implementation')
      store = artifacts.store
      focus = FocusExchange.new(artifacts).read(*report.fetch('design').values_at('version', 'sha256'))
      focus = ImplementationDiscoveries.new(artifacts).extend_focus(attempt, focus)
      new(store, path, report, store.record(attempt), focus).validate!
    end

    # @param store [ArtifactStore] slice containing the checked report and candidate
    # @param path [String, nil] selected verification report path
    # @param report [Hash, nil] verification report checked by RecordChecks
    # @param implementation [Hash, nil] matching ready attempt
    # @param focus [Hash] checked effective Focus with attempt-local discoveries
    def initialize(store, path, report, implementation, focus)
      @store = store
      @path = path
      @report = report
      @implementation = implementation
      @focus = focus
      @source = AttemptSource.new(store, report&.fetch('source'))
    end

    # @return [void] reject invalid explicit claims before publishing a report
    def validate!
      return unless recorded?

      rows.each do |row|
        checked(row)
      rescue ArtifactError => e
        raise ArtifactError, "#{row.values_at(*FIELDS).join(' ')}: #{e.message}"
      end
    end

    # @return [Hash] checked coverage keyed by typed target, including absent claims
    def read
      keys = requested.keys
      return keys.to_h { |key| [key, gap('Coverage not recorded', recorded: false)] } unless recorded?

      by_key = rows.to_h { |row| [row.values_at(*FIELDS), row] }
      keys.to_h { |key| [key, read_row(by_key[key])] }
    rescue ArtifactError => e
      keys.to_h { |key| [key, gap(e.message)] }
    end

    private

    def recorded? = @report&.key?('target_coverage')

    def rows
      section = object(@report['target_coverage'])
      assert(section.keys.sort == %w[schema_version targets] && section['schema_version'].eql?(1),
             'Unsupported target_coverage section')
      entries = items(section, 'targets').map { |row| object(row) }
      keys = entries.map { |row| row.values_at(*FIELDS) }
      assert(keys.uniq == keys && (keys - requested.keys).empty?, 'Repeated or unknown coverage target')
      entries
    end

    def requested
      @requested ||= Array(@focus['effective_focus']).filter_map do |target|
        [target.values_at(*FIELDS), target] if CodeAlignedExplanation::LEVELS.include?(target['level'])
      end.to_h
    end

    def read_row(row)
      return gap('No target-specific verification evidence recorded') unless row

      checked(row)
    rescue ArtifactError, SystemCallError => e
      gap(e.message)
    end

    def checked(row)
      status = enum(row, 'status', STATES)
      fields = FIELDS + %w[status note]
      fields += ['evidence_id'] unless status == 'uncovered'
      fields += ['test_case'] if status == 'directly_tested'
      assert(row.keys.sort == fields.sort, 'Invalid fields for target coverage status')
      note = text(row, 'note')
      return gap(note) if status == 'uncovered'

      check_discovery_binding if row['target_type'] == ImplementationDiscoveries::TYPE
      id = text(row, 'evidence_id')
      evidence = status == 'directly_tested' ? direct(row, id) : other(id)
      { 'status' => status, 'recorded' => true, 'note' => note,
        'evidence' => evidence.merge('id' => id, 'report' => @path) }
    end

    def check_discovery_binding
      return if @discovery_checked

      ref = object(@implementation.dig('comprehension', 'code_aligned'))
      model = CodeAlignedExplanation.new(@store, @report.fetch('implementation'), @implementation, @focus, @path)
      model.read_artifact(ref)
      @discovery_checked = true
    end

    def direct(row, id)
      run = @report.fetch('test_runs').find { |item| item['id'] == id }
      assert(run, 'Direct coverage requires a test run in this verification report')
      output = captured_output(text(run, 'output'), expected: run)
      test_case = object(row['test_case'])
      assert(test_case.keys.sort == %w[name path], 'Test case requires a path and exact name')
      @source.file_text(text(test_case, 'path'))
      text(test_case, 'name')
      assert(case_passed?(output, test_case), 'Captured output does not show this exact test case passed')
      { 'test_case' => test_case, 'output' => run.fetch('output') }
    end

    def case_passed?(output, test_case)
      results = output.each_line.filter_map do |line|
        payload = line.delete_prefix(CASE_PREFIX) if line.start_with?(CASE_PREFIX)
        next unless payload

        event = object(JSON.parse(payload, object_class: UniqueJsonObject))
        assert(event.keys.sort == %w[name path result], 'Invalid named test result in captured output')
        text(event, 'result') if event.slice('path', 'name') == test_case
      end
      results == ['passed']
    rescue JSON::ParserError
      raise ArtifactError, 'Invalid named test result in captured output'
    end

    def other(id)
      check = @report.fetch('checks').find { |item| item['id'] == id }
      assert(check && check['result'] == 'passed',
             'Other coverage requires a passing check in this verification report')
      if check['evidence']
        captured_output(check['evidence'])
      else
        location = check.fetch('source_location')
        lines = @source.file_text(location.fetch('path')).lines
        line = location['line']
        assert(line.is_a?(Integer) && line.between?(1, lines.size), 'Coverage inspection requires an exact source line')
      end
      check.slice('description', 'source_location', 'evidence')
    end

    def captured_output(path, expected: nil)
      directory = @path.delete_suffix('.json')
      assert(path.start_with?("#{directory}/"), 'Coverage evidence belongs to a different verification report')
      capture = @store.record("#{path}.run.json")
      assert(!expected || capture == expected, 'Coverage evidence does not match the recorded test run')
      assert(capture['output'] == path && capture.slice('source', 'implementation') ==
             @report.slice('source', 'implementation'), 'Coverage evidence belongs to a different candidate')
      assert(capture['exit_code']&.zero? && capture['failed'].to_i.zero? && capture['skipped'].to_i.zero?,
             'Coverage requires a successful capture without failed or skipped results')
      bytes = @store.read(path)
      assert(capture['output_sha256'] == Digest::SHA256.hexdigest(bytes), 'Coverage output SHA-256 changed')
      bytes
    end

    def gap(note, recorded: true)
      { 'status' => 'uncovered', 'recorded' => recorded, 'note' => note }
    end
  end
end
