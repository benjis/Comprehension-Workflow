# frozen_string_literal: true

require_relative '../../artifact_error'
require_relative 'design_index_document'
require_relative 'design_annotation_targets'

module ComprehensionWorkflow
  # Validates the design's markers and locates their content in the original document.
  class DesignBlockIndex
    BLOCK_MARKER = /\A(BLOCK-[0-9]{3,})\s*\|\s*([^|]+?)\s*\|\s*Rationale[ \t]+(.+)\z/
    RATIONALE_HEADING = /\A(RATIONALE-[0-9]{3,})[ \t]+·[ \t]+(\S.*)\z/
    RATIONALE_ID = /\ARATIONALE-[0-9]{3,}\z/
    SIGNATURE = /\A[^\s(]+\([^\r\n]*\)[ \t]+->[ \t]+\S.*\z/
    SECTIONS = { rationale: 'Design Rationale', pseudocode: 'Structured Behavioral Pseudocode' }.freeze
    METHOD_FENCE_INFO = ['', 'text'].freeze

    # @param design [Hash] identity of the checked draft
    # @param markdown [String] the UTF-8 bytes used to compute the identity
    # @return [Hash] the design identity, blocks, and rationales in document order
    def self.build(design, markdown)
      new(design, markdown).build
    end

    def initialize(design, markdown)
      @design = design
      @document = DesignIndexDocument.new(markdown)
      @lines = @document.lines
    end

    # @return [Hash] the complete index for this document
    def build
      rationale_section = section(:rationale)
      methods = method_fences(section(:pseudocode))
      methods.each do |fence|
        fail_at(fence[:start], 'Unclosed method code fence') unless fence[:finish]
      end
      fail_at(nil, 'No indexable Logical Blocks in Structured Behavioral Pseudocode') unless indexable_blocks?(methods)

      rationales = read_rationales(rationale_section)
      blocks = methods.flat_map { |fence| read_method(fence) }
      check_references(blocks, rationales)
      targets = DesignAnnotationTargets.new(@document, @design.fetch('path')).build(blocks, rationales)
      { 'design' => @design, 'blocks' => blocks, 'rationales' => rationales, 'annotation_targets' => targets }
    end

    private

    def section(role)
      name = SECTIONS.fetch(role)
      headings = @document.headings
      first, duplicate = headings.select { |heading| heading[:role] == role }
      fail_at(nil, "Missing #{name} section") unless first
      fail_at(duplicate[:line], "Duplicate #{name} section (first at line #{first[:line]})") if duplicate

      successor = headings.find { |heading| heading[:line] > first[:line] && heading[:level] <= 2 }
      first[:line]...((successor && successor[:line]) || @lines.length)
    end

    def method_fences(section)
      subheading = @document.headings.find { |heading| section.cover?(heading[:line]) && heading[:level] > 2 }
      limit = subheading ? subheading[:line] : section.end
      @document.fences.select do |fence|
        fence[:start] > section.begin && fence[:start] < limit && METHOD_FENCE_INFO.include?(fence[:info])
      end
    end

    def indexable_blocks?(methods)
      methods.any? do |fence|
        ((fence[:start] + 1)...fence[:finish]).any? { |i| block_marker?(i) }
      end
    end

    def read_rationales(section)
      boundaries = @document.headings.select { |heading| section.cover?(heading[:line]) && heading[:level] == 3 }
      boundaries << { line: section.end }
      boundaries.each_cons(2).filter_map do |heading, successor|
        title = heading.fetch(:title)
        next unless title.start_with?('RATIONALE-')

        read_rationale(heading, successor[:line])
      end
    end

    def read_rationale(heading, limit)
      line = heading.fetch(:line)
      match = RATIONALE_HEADING.match(heading.fetch(:title))
      fail_at(line, "Invalid rationale heading #{heading[:title].inspect}") unless match

      body = @document.visible_lines[(line + 1)...limit]
      fail_at(line, "#{match[1]} needs an explanation below its header") if body.all? { |text| text.strip.empty? }

      { 'id' => match[1], 'title' => match[2], 'range' => range(line, last_content_line(line, limit)) }
    end

    def read_method(fence)
      numbers = ((fence[:start] + 1)...fence[:finish]).reject { |i| @lines[i].strip.empty? }
      owner_line, signature_line, first_step = numbers
      signature_indentation = check_signature(fence[:start], owner_line, signature_line)
      markers = numbers.drop(2).select { |i| block_marker?(i) }
      fail_at(first_step || signature_line, 'Expected a Block marker before the first method step') unless
        first_step && first_step == markers.first
      check_method_body(numbers.drop(2), signature_indentation)

      method = {
        'component' => @lines[owner_line].strip, 'method_signature' => @lines[signature_line].strip,
        'method_range' => range(owner_line, numbers.last)
      }
      (markers + [fence[:finish]]).each_cons(2).map { |line, limit| read_block(line, limit, method) }
    end

    def check_signature(fence_line, owner_line, signature_line)
      fail_at(fence_line, 'Expected a component and a method signature') unless owner_line && signature_line

      signature = @lines[signature_line]
      indentation = indent(signature)
      unless SIGNATURE.match?(signature.strip) && deeper_indentation?(indentation, indent(@lines[owner_line]))
        fail_at(signature_line, 'Expected an indented method signature (name(parameters) -> result)')
      end
      indentation
    end

    def check_method_body(numbers, signature_indentation)
      # A single fence owns one method. Indentation within the method defines its own control flow.
      numbers.each do |number|
        next if deeper_indentation?(indent(@lines[number]), signature_indentation)

        fail_at(number, 'Method steps must be indented below the signature (one method per fence)')
      end
    end

    def read_block(line, limit, method)
      marker = @lines[line]
      match = BLOCK_MARKER.match(marker.strip)
      fail_at(line, "Invalid Block marker #{marker.strip.inspect}") unless match && !match[2].strip.empty?

      id, title, rationale_field = match.captures
      steps = ((line + 1)...limit)
      first = steps.find { |i| !@lines[i].strip.empty? }
      fail_at(line, "#{id} needs a method step") unless first
      fail_at(line, "#{id} indentation must match its first step at line #{first}") unless
        indent(marker) == indent(@lines[first])

      method.merge('id' => id, 'title' => title.strip, 'marker_line' => line,
                   'range' => range(first, last_content_line(first, limit)),
                   'rationale_ids' => rationale_ids(rationale_field, id, line))
    end

    def rationale_ids(field, block_id, line)
      return [] if field == '—'

      ids = field.split(',', -1).map(&:strip)
      fail_at(line, "#{block_id} has an invalid Rationale field") unless ids.all? { |id| RATIONALE_ID.match?(id) }
      ids
    end

    def check_references(blocks, rationales)
      check_unique_ids(blocks, 'Block') { |block| block.fetch('marker_line') }
      known = check_unique_ids(rationales, 'Rationale') { |reason| reason.fetch('range').fetch('start_line') }
      blocks.each do |block|
        missing = block.fetch('rationale_ids').find { |id| !known.key?(id) }
        fail_at(block.fetch('marker_line'), "#{block.fetch('id')} references missing #{missing}") if missing
      end
    end

    def check_unique_ids(entries, kind)
      entries.each_with_object({}) do |entry, seen|
        line = yield entry
        id = entry.fetch('id')
        fail_at(line, "Duplicate #{kind} ID #{id} (lines #{seen[id]} and #{line})") if seen.key?(id)

        seen[id] = line
      end
    end

    def block_marker?(number)
      @lines[number].lstrip.start_with?('BLOCK-')
    end

    def indent(line)
      line[/\A[ \t]*/]
    end

    def deeper_indentation?(child, parent)
      child.length > parent.length && child.start_with?(parent)
    end

    def last_content_line(first, limit)
      (first...limit).reverse_each.find { |i| !@lines[i].strip.empty? }
    end

    def range(first, last)
      { 'start_line' => first, 'end_line' => last }
    end

    def fail_at(line, message)
      location = [@design.fetch('path'), line].compact.join(':')
      raise ArtifactError, "#{location}: #{message}"
    end
  end
end
