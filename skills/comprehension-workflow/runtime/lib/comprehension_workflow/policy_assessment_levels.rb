# frozen_string_literal: true

require_relative 'artifact_error'
require_relative 'record_fields'

module ComprehensionWorkflow
  # Validates category and example references and resolves their approved Policy levels.
  class PolicyAssessmentLevels
    include RecordFields

    # @param policy [Hash] effective project policy
    def initialize(policy)
      @categories = policy.fetch('categories')
      @examples = policy.fetch('examples')
      @levels = policy.fetch('levels')
    end

    # @param entries [Array<Hash>] assessments for a block or implementation finding
    # @param field [String] location of the input list for diagnostics
    # @param evidence_keys [Array<String>] additional required fields checked by the caller
    # @return [Array<Hash>] assessments with their resolved levels, in input order
    def resolve(entries, field, evidence_keys: [])
      assert(entries.is_a?(Array) && !entries.empty?, "#{field}: expected a nonempty list")
      seen = {}
      entries.map.with_index do |entry, index|
        location = "#{field}[#{index}]"
        check_entry(entry, location, evidence_keys)
        yield entry, location if block_given?
        category = entry.fetch('category')
        assert(@categories.key?(category), "#{location}.category: unknown category #{category.inspect}")
        assert(!seen.key?(category), "#{location}.category: repeated category #{category}")
        seen[category] = true
        entry.merge('level' => assessment_level(entry, category, location))
      end
    end

    # @param assessments [Array<Hash>] nonempty list of resolved assessments
    # @return [String] the deepest level represented by those assessments
    def deepest(assessments)
      deepest_level(assessments.map { |entry| entry.fetch('level') })
    end

    private

    def check_entry(entry, location, evidence_keys)
      assert(entry.is_a?(Hash), "#{location}: expected an object")
      required = %w[category reason] + evidence_keys
      missing = required - entry.keys
      unknown = entry.keys - required - ['example_ids']
      assert(missing.empty?, "#{location}: missing keys #{missing.join(', ')}")
      assert(unknown.empty?, "#{location}: unknown keys #{unknown.join(', ')}")
      reason = entry.fetch('reason')
      assert(reason.is_a?(String) && reason.valid_encoding? && reason.encoding.ascii_compatible? &&
             reason.match?(/[^[:space:]]/), "#{location}.reason: expected a nonblank String")
    end

    def assessment_level(entry, category, location)
      ids = entry.fetch('example_ids', [])
      field = "#{location}.example_ids"
      assert(ids.is_a?(Array), "#{field}: expected a list")
      assert(ids.uniq == ids, "#{field}: repeated example ID")
      return @categories.fetch(category).fetch('level') if ids.empty?

      # Applicable examples replace the category default for this assessment.
      levels = ids.map do |id|
        example = @examples[id]
        assert(example, "#{field}: unknown example #{id.inspect}")
        assert(example.fetch('category') == category, "#{field}: #{id} does not belong to #{category}")
        example.fetch('level')
      end
      deepest_level(levels)
    end

    def deepest_level(levels)
      levels.max_by { |level| @levels.index(level) }
    end
  end
end
