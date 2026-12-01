# frozen_string_literal: true

module ComprehensionWorkflow
  # Adds explicitly identified design elements to the existing Block and Rationale index.
  class DesignAnnotationTargets
    TYPES = {
      'CONCEPT' => 'new_concept',
      'RESPONSIBILITY' => 'responsibility',
      'DATA-STRUCTURE' => 'data_structure',
      'DATA-FLOW' => 'data_flow'
    }.freeze
    PREFIX = /\A(#{Regexp.union(TYPES.keys).source})-/
    HEADING = /\A((?:#{Regexp.union(TYPES.keys).source})-[0-9]{3,})[ \t]+·[ \t]+(\S.*)\z/

    # @param document [DesignIndexDocument] parsed Markdown with original line positions
    # @param path [String] draft path for diagnostics
    def initialize(document, path)
      @document = document
      @path = path
    end

    # @return [Array<Hash>] stable IDs and source locations of explicitly marked headings
    def headings
      seen = {}
      @document.headings.each_with_index.filter_map do |heading, index|
        prefix = PREFIX.match(heading.fetch(:title))
        next unless prefix

        entry = heading_entry(heading, index, TYPES.fetch(prefix[1]))
        id = entry.fetch('id')
        fail_at(heading, "Duplicate annotation target ID #{id} (first at line #{seen[id]})") if seen.key?(id)
        seen[id] = heading.fetch(:line)
        entry
      end
    end

    # @param blocks [Array<Hash>] checked Logical Blocks
    # @param rationales [Array<Hash>] checked Design Rationales
    # @return [Array<Hash>] all annotation targets in document order
    def build(blocks, rationales)
      block_targets = blocks.map do |block|
        target('logical_block', block.fetch('id'), block.fetch('title'),
               block.fetch('marker_line'), block.dig('range', 'end_line'))
      end
      rationale_targets = rationales.map do |reason|
        target('design_rationale', reason.fetch('id'), reason.fetch('title'),
               *reason.fetch('range').values_at('start_line', 'end_line'))
      end
      (headings + block_targets + rationale_targets).sort_by { |entry| entry.dig('range', 'start_line') }
    end

    private

    def heading_entry(heading, index, type)
      match = HEADING.match(heading.fetch(:title))
      fail_at(heading, 'Expected a level 3 annotation target heading with an ID, middle dot and title') unless
        heading.fetch(:level) == 3 && match

      line = heading.fetch(:line)
      following = @document.headings.drop(index + 1).find { |entry| entry.fetch(:level) <= 3 }
      limit = following ? following.fetch(:line) : @document.lines.length
      last = (line...limit).reverse_each.find { |number| !@document.lines[number].strip.empty? }
      target(type, *match.captures, line, last)
    end

    def target(type, id, title, first, last)
      { 'target_type' => type, 'id' => id, 'title' => title, 'range' => { 'start_line' => first, 'end_line' => last } }
    end

    def fail_at(heading, message)
      raise ArtifactError, "#{@path}:#{heading.fetch(:line)}: #{message}"
    end
  end
end
