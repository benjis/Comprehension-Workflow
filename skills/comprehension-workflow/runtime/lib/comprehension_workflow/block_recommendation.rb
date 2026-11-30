# frozen_string_literal: true

require_relative 'artifact_error'
require_relative 'policy_assessment_levels'
require_relative 'record_fields'

module ComprehensionWorkflow
  # Resolves levels from semantic assessments supplied for a checked design and policy.
  class BlockRecommendation
    include RecordFields

    # @param index [Hash] checked design and its block ranges in document order
    # @param policy [Hash] effective policy from Policy.load_for_project
    # @param blocks [Hash] agent-supplied assessments and questions keyed by block ID
    # @return [Hash] design identity and recommendations in document order
    # @raise [ArtifactError] if the assessment data or its references are invalid
    def self.build(index, policy, blocks)
      new(index, policy).build(blocks)
    end

    def initialize(index, policy)
      @index = index
      @assessment_levels = PolicyAssessmentLevels.new(policy)
    end

    # @param blocks [Hash] input entries keyed by block ID
    # @return [Hash] validated recommendation result
    def build(blocks)
      indexed = @index.fetch('blocks')
      check_keys(blocks, 'blocks', indexed.map { |block| block.fetch('id') })
      results = indexed.map { |block| recommend(block, blocks.fetch(block.fetch('id'))) }
      { 'design' => @index.fetch('design'), 'blocks' => results }
    end

    private

    def recommend(block, input)
      id = block.fetch('id')
      field = "blocks.#{id}"
      check_keys(input, field, [], optional: %w[assessments needs_context])
      assert(!input.empty?, "#{field}: expected assessments or needs_context")

      result = { 'block_id' => id, 'status' => 'needs_context', 'level' => nil }
      if input.key?('needs_context')
        result['needs_context'] = collection(input['needs_context'], "#{field}.needs_context") do |question, location|
          check_keys(question, location, %w[line reason])
          validate_evidence(question, block, location)
          question
        end
      end
      return result unless input.key?('assessments')

      assessments = @assessment_levels.resolve(input['assessments'], "#{field}.assessments",
                                               evidence_keys: ['line']) do |entry, location|
        validate_line(entry.fetch('line'), block, location)
      end
      result.merge('status' => 'recommended', 'level' => @assessment_levels.deepest(assessments),
                   'assessments' => assessments)
    end

    def validate_evidence(entry, block, location)
      validate_line(entry.fetch('line'), block, location)
      reason = entry.fetch('reason')
      assert(reason.is_a?(String) && reason.valid_encoding? && reason.encoding.ascii_compatible? &&
             reason.match?(/[^[:space:]]/), "#{location}.reason: expected a nonblank String")
    end

    def validate_line(line, block, location)
      range = block.fetch('range')
      first = range.fetch('start_line')
      last = range.fetch('end_line')
      assert(line.is_a?(Integer) && line.between?(first, last),
             "#{location}.line: expected an integer in the block's lines #{first}–#{last}")
    end

    def collection(list, field)
      assert(list.is_a?(Array) && !list.empty?, "#{field}: expected a nonempty list")
      list.map.with_index { |entry, index| yield(entry, "#{field}[#{index}]") }
    end

    def check_keys(input, field, required, optional: [])
      assert(input.is_a?(Hash), "#{field}: expected an object")
      missing = required - input.keys
      unknown = input.keys - required - optional
      assert(missing.empty?, "#{field}: missing keys #{missing.join(', ')}")
      assert(unknown.empty?, "#{field}: unknown keys #{unknown.join(', ')}")
    end
  end
end
