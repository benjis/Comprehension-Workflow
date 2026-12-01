# frozen_string_literal: true

require_relative 'attempt_source'
require_relative 'design_block_index'
require_relative 'implementation_discoveries'
require_relative 'unique_json_object'

module ComprehensionWorkflow
  # Validates the authored teaching content and enriches it with checked design and code.
  class CodeAlignedExplanation
    include RecordFields

    FIELDS = %w[target_type target_id].freeze
    LEVELS = %w[summary walkthrough].freeze
    REFERENCE = %r{\Aversions/(v[1-9][0-9]*\.(?:0|[1-9][0-9]*))/verification/[1-9][0-9]*\.json\z}

    # @param store [ArtifactStore] target slice
    # @param attempt [String] final Implementation Attempt record path
    # @param implementation [Hash] checked attempt, with no source identity during capture
    # @param focus [Hash] checked Focus selection and effective targets
    # @param report [String, nil] matching Independent Verification record path
    def initialize(store, attempt, implementation, focus, report)
      @store = store
      @attempt = attempt
      @implementation = implementation
      @focus = focus
      @report = report
      @source = AttemptSource.new(store, implementation['source'])
    end

    # @param bytes [String] exact code-aligned explanation artifact bytes
    # @return [Hash] source identity, artifact digest and per-target review content or gaps
    def read(bytes)
      data = object(JSON.parse(bytes, object_class: UniqueJsonObject))
      check_identity(data)
      goals = @focus.fetch('effective_focus') || []
      requested = goals.select { |target| LEVELS.include?(target['level']) }
      entries = index_entries(data, requested)
      gaps = index_entries(data, requested, field: 'gaps')
      assert(!entries.keys.intersect?(gaps.keys), 'A target cannot have both an explanation and a gap')
      {
        'sha256' => Digest::SHA256.hexdigest(bytes),
        'source_sha256' => data.fetch('source_sha256'),
        'targets' => requested.map { |goal| read_target(goal, entries, gaps) }
      }
    rescue JSON::ParserError => e
      raise ArtifactError, "Invalid code-aligned explanation JSON: #{e.message}"
    end

    # @param goal [Hash] effective Focus Target
    # @param entry [Hash] proposed source-bound explanation
    # @return [Hash] checked content before independent verification
    def check_capture(goal, entry)
      assert(entry['level'] == goal['level'], 'Explanation does not match the requested Focus depth')
      excerpts = items(entry, 'source_ranges').map { |range| object(range).merge('code' => @source.excerpt(range)) }
      assert(!excerpts.empty?, 'At least one verified code excerpt is required')
      design_context(goal).merge('excerpts' => excerpts, 'overview' => text(entry, 'overview'),
                                 'notes' => notes(entry, excerpts), 'example' => example(entry))
    end

    # @param reference [Hash] artifact path under the attempt and its exact SHA-256
    # @return [Hash] checked review content
    def read_artifact(reference)
      path = text(object(reference), 'path')
      directory = Regexp.escape(@attempt.delete_suffix('.json'))
      assert(%r{\A#{directory}/[^/]+\.json\z}.match?(path),
             'Code-aligned explanation must be JSON evidence under this attempt')
      bytes = @store.read(path)
      assert(Digest::SHA256.hexdigest(bytes) == reference['sha256'],
             'Code-aligned explanation artifact digest does not match')
      read(bytes)
    end

    # @param goal [Hash] checked Focus Target for this attempt
    # @return [Hash] Approved Design content or the registered discovery comparison
    def design_context(goal)
      return goal.slice('title', 'related', 'comparison') if goal['target_type'] == ImplementationDiscoveries::TYPE

      unless @index
        design, @markdown = @store.read_design(@implementation.dig('design', 'version'))
        assert(design == @implementation['design'], 'Approved Design bytes changed')
        @index = DesignBlockIndex.build(design, @markdown)
      end
      group = goal['target_type'] == 'logical_block' ? 'blocks' : 'rationales'
      node = @index.fetch(group).find { |item| item['id'] == goal['target_id'] }
      assert(node, 'Focus Target does not exist in the Approved Design')
      first, last = node.fetch('range').values_at('start_line', 'end_line')
      first += 1 if group == 'rationales'
      { 'title' => node.fetch('title'), 'design_text' => @markdown.lines[(first - 1)...last].join,
        'related' => group == 'blocks' ? node.fetch('rationale_ids', []) : linked_blocks(node.fetch('id')) }
    end

    private

    def check_identity(data)
      assert(data['schema_version'].eql?(1), 'Unsupported code-aligned explanation schema')
      assert(data['implementation'] == @attempt && data['design'] == @implementation['design'],
             'Code-aligned explanation belongs to a different Design or Implementation Attempt')
      assert(data['source_sha256'] == PolicySnapshot.digest(@implementation.fetch('source')),
             'Code-aligned explanation Source Identity does not match the attempt')
      selection = @focus.dig('selection', 'record', 'selection_sha256')
      assert(data.key?('selection_sha256') && data['selection_sha256'] == selection,
             'Code-aligned explanation Focus Selection does not match the attempt')
      assert(data['discovery_sha256'] == @focus['discovery_sha256'],
             'Code-aligned explanation does not match the attempt discovery records')
    end

    def index_entries(data, requested, field: 'targets')
      keys = requested.map { |target| target.values_at(*FIELDS) }
      return {} if field == 'gaps' && !data.key?(field)

      items(data, field).each_with_object({}) do |entry, index|
        key = object(entry).values_at(*FIELDS)
        assert(keys.include?(key) && !index.key?(key), 'Unknown or repeated code-aligned Focus Target')
        index[key] = entry
      end
    end

    def read_target(goal, entries, gaps)
      result = goal.slice(*FIELDS, 'level', 'title', 'related')
      key = goal.values_at(*FIELDS)
      if gaps.key?(key)
        entry = gaps.fetch(key)
        return result.merge('gap' => text(entry, 'reason'), 'gap_status' => enum(entry, 'status', %w[missing stale]))
      end

      entry = entries[key]
      assert(entry, 'Explanation is missing at the requested depth')
      content = check_capture(goal, entry)
      check_example_evidence(content['example']) if content.dig('example', 'kind') == 'executed'
      result.merge(content, 'evidence' => evidence(entry))
    rescue ArtifactError => e
      result.merge('gap' => e.message)
    end

    def linked_blocks(id)
      @index.fetch('blocks').filter_map { |node| node['id'] if node.fetch('rationale_ids', []).include?(id) }
    end

    def notes(entry, excerpts)
      list = items(entry, 'notes')
      if entry['target_type'] != 'design_rationale'
        assert(!list.empty?, 'Add teaching notes that describe the source lines')
      end
      list.map do |note|
        object(note)
        path = text(note, 'path')
        line = note['line']
        covered = line.is_a?(Integer) && excerpts.any? do |range|
          range['path'] == path && line.between?(*range.values_at('start_line', 'end_line'))
        end
        assert(covered, 'Teaching note must point to a line in an excerpt')
        { 'path' => path, 'line' => line, 'text' => text(note, 'text') }
      end
    end

    def example(entry)
      example = entry['example']
      required = entry['target_type'] != 'design_rationale' && entry['level'] == 'walkthrough'
      assert(example || !required, 'A Walkthrough needs a concrete example for this target')
      return unless example

      enum(object(example), 'kind', %w[illustrative executed])
      steps = items(example, 'steps')
      assert(steps.length >= 2 && steps.all? { |step| step.is_a?(String) && !step.strip.empty? },
             'An example needs input and outcome steps')
      example.slice('kind', 'steps', 'evidence')
    end

    def check_example_evidence(example)
      reference = object(example['evidence'])
      record = linked_evidence(reference)
      assert(record['record'] == @report && record['exit_code']&.zero?,
             'Executed examples need a successful run in final independent verification')
      output = @store.read(text(record, 'output')).lines(chomp: true)
      assert((example.fetch('steps') - output).empty?, 'Executed example steps must appear in the recorded output')
    end

    def evidence(entry)
      refs = items(entry, 'evidence')
      assert(!refs.empty?, 'Link at least one verification or attempt evidence item')
      refs.map { |ref| linked_evidence(object(ref)) }
    end

    def linked_evidence(ref)
      path = text(ref, 'record')
      id = text(ref, 'id')
      assert(path == @attempt || REFERENCE.match?(path), 'Unsupported explanation evidence reference')
      record = path == @attempt ? @implementation : RecordChecks.new(@store).check(path)
      assert(path == @attempt || path == @report || historical_report?(path, record),
             'Evidence must belong to the final attempt or an earlier Design version')
      entry = evidence_entries(record).find { |item| item['id'] == id }
      assert(entry, "Unknown explanation evidence #{id}")
      entry.merge('record' => path)
    end

    def historical_report?(path, record)
      version = @implementation.dig('design', 'version')
      earlier = @store.versions.take_while { |candidate| candidate != version }
      earlier.include?(REFERENCE.match(path)[1]) && record.dig('design', 'slice_id') == @store.slice_id
    end

    def evidence_entries(record)
      %w[test_runs checks findings].flat_map { |key| record.fetch(key, []) }
    end
  end
end
