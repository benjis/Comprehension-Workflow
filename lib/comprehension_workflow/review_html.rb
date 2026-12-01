# frozen_string_literal: true

require 'cgi'
require 'erb'
require_relative 'design_index_document'
require_relative 'review_focus'
require_relative 'review_annotations'

module ComprehensionWorkflow
  # Lays out the checked design for offline reading using its original line positions.
  class ReviewHtml
    TEMPLATE = File.join(__dir__, 'review_html.erb')
    BULLET = /\A {0,3}[-+*][ \t]+(.+)\z/
    TABLE_SEPARATOR = /\A[ \t]*\|?[ \t]*:?-+:?[ \t]*(?:\|[ \t]*:?-+:?[ \t]*)+\|?[ \t]*\z/
    INLINE = /(?<code>`+)(?=[^`]).*?\k<code>(?!`)|\*\*[^*]+\*\*/

    # @param markdown [String] the exact UTF-8 bytes of the saved design
    # @param index [Hash] the validated Block and Rationale index for those bytes
    # @param focus [ReviewFocus, nil] checked Focus presentation for a pending review
    # @param typed_focus [TypedReviewFocus, nil] optional typed Focus presentation
    # @return [String] the complete standalone HTML document
    def self.render(markdown, index, focus = nil, typed_focus: nil)
      new(markdown, index, focus, typed_focus).render
    end

    def initialize(markdown, index, focus, typed_focus)
      document = DesignIndexDocument.new(markdown)
      @lines = document.lines
      @headings = document.headings.to_h { |heading| [heading.fetch(:line), heading] }
      @fences = document.fences.to_h { |fence| [fence.fetch(:start), fence] }
      @design = index.fetch('design')
      @focus = focus
      @typed_focus = typed_focus
      @annotations = ReviewAnnotations.new(index, @lines) if typed_focus&.submission_enabled
      @target_ids_by_line = index.fetch('annotation_targets').to_h do |target|
        [target.dig('range', 'start_line'), target.fetch('id')]
      end
      @blocks = index.fetch('blocks')
      @markers = @blocks.to_h { |block| [block.fetch('marker_line'), block] }
      @rationales = index.fetch('rationales').to_h { |reason| [reason.dig('range', 'start_line'), reason] }
    end

    # @return [String] a UTF-8 HTML document ready for standard output
    def render
      template = @typed_focus ? TypedReviewFocus::TEMPLATE : TEMPLATE
      ERB.new(File.read(template, encoding: 'UTF-8'), trim_mode: '-').result(binding)
    end

    private

    def body
      parts = []
      line = 1
      while line < @lines.length
        html, line = render_element(line)
        parts << html
      end
      parts.join("\n")
    end

    def render_element(line)
      return ['', line + 1] if @lines[line].strip.empty?
      return heading_element(line, @headings.fetch(line)) if @headings.key?(line)
      return code_element(@fences.fetch(line)) if @fences.key?(line)
      return table_element(line) if table_start?(line)
      return bullet_element(line) if BULLET.match?(@lines[line])

      paragraph_element(line)
    end

    def heading_element(line, heading)
      last = heading.fetch(:end_line)
      text = @lines[line..last].join("\n")
      text = text.sub(DesignIndexDocument::HEADING) { Regexp.last_match(2) } if last == line
      text = text.sub(/\n[=-]+[ \t]*\z/, '') if last > line
      text = text.sub(/[ \t]+#{DesignIndexDocument::SECTION_COMMENT.source}[ \t]*\z/, '')
      text = text.sub(/[ \t]+#+[ \t]*\z/, '') if last == line

      reason = @rationales[line]
      level = heading.fetch(:level)
      attributes = heading_attributes(reason, level, line)
      html = "<h#{level}#{attributes}>#{inline(text)}</h#{level}>"
      html = decorate_heading(html, reason, @target_ids_by_line[line])
      html += rationale_backlinks(reason) if reason
      [html, last + 1]
    end

    def decorate_heading(html, reason, annotation_id)
      return @typed_focus.rationale(html, reason.fetch('id')) if reason && @typed_focus
      return html unless @annotations && annotation_id

      %(<div class="annotation-heading">#{html}#{ReviewAnnotations.button(annotation_id)}</div>)
    end

    def code_element(fence)
      finish = fence[:finish] || @lines.length
      range = (fence.fetch(:start) + 1)...finish
      lines = range.map do |line|
        marker = @markers[line]
        marker ? block_marker(@lines[line], marker) : escape(@lines[line])
      end
      source = lines.join("\n")
      html = @typed_focus ? @typed_focus.code(source, range) : "<pre><code>#{source}</code></pre>"
      [html, finish + 1]
    end

    def heading_attributes(reason, level, line)
      return %( id="#{escape(reason.fetch('id'))}") if reason
      return %( id="#{@target_ids_by_line.fetch(line)}") if @target_ids_by_line.key?(line)
      return %( id="section-#{line}") if @typed_focus && level == 2

      ''
    end

    def block_marker(text, block)
      label, separator, references = text.rpartition('|')
      # Limit links to the reference field even when the title names a Rationale.
      linked = escape(references).gsub(/RATIONALE-[0-9]{3,}/) { |id| anchor(id) }
      marker = escape(label + separator)
      marker = @focus.trigger(marker, block) if @focus
      %(<span class="block-marker" id="#{escape(block.fetch('id'))}">#{marker}#{linked}</span>)
    end

    def rationale_backlinks(reason)
      id = reason.fetch('id')
      references = @blocks.select { |block| block.fetch('rationale_ids').include?(id) }
      return '' if references.empty?

      links = references.map { |block| anchor(block.fetch('id')) }
      %(<div class="backlinks">#{links.join(' ')}</div>)
    end

    def paragraph_element(start)
      finish = start + 1
      while (line = @lines[finish]) && !line.strip.empty? && !@headings.key?(finish) && !@fences.key?(finish) &&
            !BULLET.match?(line) && !table_start?(finish)
        finish += 1
      end
      ["<p>#{@lines[start...finish].map { |line| inline(line) }.join("<br>\n")}</p>", finish]
    end

    def bullet_element(start)
      finish = start
      items = []
      while (line = @lines[finish]) && (item = BULLET.match(line))
        items << "<li>#{inline(item[1])}</li>"
        finish += 1
      end
      ["<ul>\n#{items.join("\n")}\n</ul>", finish]
    end

    def table_start?(line)
      @lines[line].include?('|') && TABLE_SEPARATOR.match?(@lines[line + 1])
    end

    def table_element(start)
      finish = start + 2
      rows = []
      while (line = @lines[finish]) && line.include?('|') && !@headings.key?(finish) && !@fences.key?(finish)
        rows << table_row(line, 'td')
        finish += 1
      end
      header = table_row(@lines[start], 'th')
      table = "<table><thead>#{header}</thead><tbody>#{rows.join}</tbody></table>"
      [%(<div class="table-wrap">#{table}</div>), finish]
    end

    def table_row(line, tag)
      cells = line.strip.delete_prefix('|').delete_suffix('|').split(/(?<!\\)\|/, -1)
      "<tr>#{cells.map { |cell| "<#{tag}>#{inline(cell.strip)}</#{tag}>" }.join}</tr>"
    end

    def inline(text)
      escape(text).gsub(INLINE) do |fragment|
        if (ticks = Regexp.last_match[:code])
          "<code>#{fragment[ticks.length...-ticks.length]}</code>"
        else
          "<strong>#{fragment[2...-2]}</strong>"
        end
      end
    end

    def anchor(id)
      %(<a href="##{escape(id)}">#{escape(id)}</a>)
    end

    def escape(text)
      CGI.escapeHTML(text)
    end
  end
end
