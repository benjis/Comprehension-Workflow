# frozen_string_literal: true

require_relative 'artifact_store'
require_relative 'design_block_index'
require_relative 'policy_assessment_levels'
require_relative 'record_fields'

module ComprehensionWorkflow
  # Checks submitted implementation findings and resolves their handoff priorities.
  class ImplementationEscalation
    include RecordFields

    FIELDS = %w[id relation fact comparison source design_line].freeze
    RELATION_STATUS = {
      'already_designed' => 'unchanged',
      'design_conflict' => 'design_defect_required',
      'needs_context' => 'needs_context'
    }.freeze
    ID = /\AIMPL-[0-9]{3,}\z/

    # @param checked_context [Hash] verified approved draft and current attempt
    # @param policy [Hash] effective project policy
    # @param candidates [Array<Hash>] submitted implementation findings
    # @return [Hash] resolved findings and suggested next action
    # @raise [ArtifactError] if any finding or reference is invalid
    def self.build(checked_context, policy, candidates)
      new(checked_context, policy).build(candidates)
    end

    def initialize(context, policy)
      @context = context
      @assessment_levels = PolicyAssessmentLevels.new(policy)
      @checked_sources = {}
    end

    # @param candidates [Array<Hash>] findings in their presentation order
    # @return [Hash] read-only query result for the checked attempt
    def build(candidates)
      assert(candidates.is_a?(Array), 'candidates: expected an array')
      seen = {}
      results = candidates.map.with_index { |candidate, index| resolve(candidate, "candidates[#{index}]", seen) }
      {
        'design' => @context.fetch(:design), 'implementation' => @context.fetch(:implementation),
        'action' => next_action(results), 'candidates' => results
      }
    end

    private

    def resolve(candidate, field, seen)
      validate_candidate(candidate, field, seen)
      relation = candidate.fetch('relation')
      unless relation == 'new_compatible'
        return candidate.merge('status' => RELATION_STATUS.fetch(relation), 'level' => nil)
      end

      assessments = @assessment_levels.resolve(candidate['assessments'], "#{field}.assessments")
      level = @assessment_levels.deepest(assessments)
      status = level == 'agent_managed' ? 'unchanged' : 'escalated'
      candidate.merge('status' => status, 'level' => level, 'assessments' => assessments)
    end

    def validate_candidate(candidate, field, seen)
      assert(candidate.is_a?(Hash), "#{field}: expected an object")
      relation = candidate['relation']
      fields = relation == 'new_compatible' ? FIELDS + ['assessments'] : FIELDS
      check_keys(candidate, field, fields, optional: ['block_ids'])
      assert(RELATION_STATUS.key?(relation) || relation == 'new_compatible', "#{field}.relation: unknown relation")
      validate_id(candidate['id'], field, seen)
      %w[fact comparison].each { |key| validate_text(candidate[key], "#{field}.#{key}") }
      validate_source(candidate['source'], "#{field}.source")
      validate_line(candidate['design_line'], @context.fetch(:markdown).lines.length, "#{field}.design_line")
      validate_block_ids(candidate.fetch('block_ids', []), "#{field}.block_ids")
    end

    def validate_id(id, field, seen)
      assert(id.is_a?(String) && id.ascii_only? && ID.match?(id) && id.delete_prefix('IMPL-').to_i.positive?,
             "#{field}.id: expected IMPL- followed by at least three digits and a positive number")
      assert(!seen.key?(id), "#{field}.id: repeated ID #{id}")
      seen[id] = true
    end

    def validate_source(source, field)
      check_keys(source, field, %w[path sha256 line])
      relative = source['path']
      validate_text(relative, "#{field}.path")
      digest = source['sha256']
      assert(digest.is_a?(String) && digest.ascii_only? && ArtifactStore::DIGEST.match?(digest),
             "#{field}.sha256: expected a SHA-256 digest")

      sha256, lines = @checked_sources[relative] ||= source_identity(relative, "#{field}.path")
      assert(sha256 == digest, "#{field}.sha256: #{relative} does not match the submitted digest")
      validate_line(source['line'], lines, "#{field}.line")
    end

    def source_identity(relative, field)
      path = @context.fetch(:store).project_path(relative)
      bytes = File.open(path, File::RDONLY | File::NONBLOCK) do |file|
        assert(file.stat.file?, "#{field}: #{relative} must be a regular file")
        file.binmode.read
      end
      markdown = bytes.force_encoding(Encoding::UTF_8)
      assert(markdown.valid_encoding?, "#{field}: #{relative} must contain UTF-8 text")
      [Digest::SHA256.hexdigest(bytes), markdown.lines.length]
    rescue EncodingError, SystemCallError => e
      raise ArtifactError, "#{field}: #{relative}: #{e.message}"
    end

    def validate_block_ids(ids, field)
      assert(ids.is_a?(Array) && ids.uniq == ids, "#{field}: expected a list of distinct Design Block IDs")
      return if ids.empty?

      @block_ids ||= DesignBlockIndex.build(@context.fetch(:design), @context.fetch(:markdown))
                                     .fetch('blocks').map { |block| block.fetch('id') }
      unknown = ids - @block_ids
      assert(unknown.empty?, "#{field}: unknown Design Blocks #{unknown.inspect}")
    end

    def validate_line(line, last, field)
      assert(line.is_a?(Integer) && line.between?(1, last), "#{field}: expected an integer between 1 and #{last}")
    end

    def validate_text(value, field)
      assert(value.is_a?(String) && value.valid_encoding? && value.encoding.ascii_compatible? &&
             value.match?(/[^[:space:]]/), "#{field}: expected a nonblank String")
    end

    def check_keys(value, field, required, optional: [])
      assert(value.is_a?(Hash), "#{field}: expected an object")
      missing = required - value.keys
      unknown = value.keys - required - optional
      assert(missing.empty?, "#{field}: missing keys #{missing.join(', ')}")
      assert(unknown.empty?, "#{field}: unknown keys #{unknown.join(', ')}")
    end

    def next_action(results)
      statuses = results.map { |result| result.fetch('status') }
      return 'design_defect_required' if statuses.include?('design_defect_required')
      return 'needs_context' if statuses.include?('needs_context')

      'continue'
    end
  end
end
