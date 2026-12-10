# frozen_string_literal: true

module ComprehensionWorkflow
  # Finds the top-level headings and fenced blocks used by the design document format.
  class DesignIndexDocument
    SECTION_NAMES = {
      'Design Rationale' => :rationale,
      '设计理由' => :rationale,
      'Structured Behavioral Pseudocode' => :pseudocode,
      '结构化行为伪代码' => :pseudocode
    }.freeze
    SECTION_TAGS = { 'design-rationale' => :rationale, 'structured-pseudocode' => :pseudocode }.freeze
    SECTION_COMMENT = /<!-- cw:(design-rationale|structured-pseudocode) -->/
    HEADING = /\A {0,3}(\#{1,6})(?:[ \t]+|\z)(.*)\z/
    FENCE = /\A {0,3}(~~~+|```+)(.*)\z/
    COMMENT_OR_CODE = /(?<ticks>`+)(?=[^`]).*?\k<ticks>(?!`)|<!--.*?(?:-->|\z)/
    SETEXT_UNDERLINE = /\A {0,3}(=+|-+)[ \t]*\z/
    THEMATIC_BREAK = /\A {0,3}(?:(?:\*[ \t]*){3,}|(?:-[ \t]*){3,}|(?:_[ \t]*){3,})\z/
    LIST_ITEM = /\A( {0,3}(?:[-+*]|[0-9]{1,9}[.)]))( +|\t+|\z)/

    attr_reader :lines, :headings, :fences, :visible_lines

    # @param markdown [String] the validated UTF-8 document
    # @return [DesignIndexDocument] structural locations using the original line numbers
    def initialize(markdown)
      @lines = [nil, *markdown.lines(chomp: true)]
      @visible_lines = lines.dup
      @headings = []
      @fences = []
      @paragraph = []
      @open_fence = nil
      @in_comment = false
      @list_indent = nil

      (1...lines.length).each { |number| scan_line(lines[number], number) }
    end

    private

    def scan_line(line, number)
      return close_fence(line, number) if @open_fence

      return skip_comment_line(line, number) if @in_comment

      # A Setext underline promotes the preceding top-level paragraph to a heading.
      underline = SETEXT_UNDERLINE.match(line)
      return record_setext_heading(underline[1]) if underline && !@paragraph.empty?

      if in_list?(line) || line.match?(/\A {0,3}>/)
        @paragraph.clear
        return
      end

      opening = FENCE.match(line)
      return open_fence(opening, number) if fence_opening?(opening)

      scan_text(line, number)
    end

    def skip_comment_line(line, number)
      @paragraph.clear
      @visible_lines[number] = ''
      @in_comment = false if line.include?('-->')
    end

    def fence_opening?(match)
      match && !(match[1].start_with?('`') && match[2].include?('`'))
    end

    def open_fence(match, number)
      @paragraph.clear
      @open_fence = { start: number, delimiter: match[1], info: match[2].strip, finish: nil }
      @fences << @open_fence
    end

    def close_fence(line, number)
      closing = FENCE.match(line)
      return unless closing && closing[2].strip.empty? && closing[1].start_with?(@open_fence.fetch(:delimiter))

      @open_fence[:finish] = number
      @open_fence = nil
    end

    def in_list?(line)
      return true if @list_indent && (line.strip.empty? || line[/\A[ \t]*/].length >= @list_indent)

      item = LIST_ITEM.match(line)
      @list_indent = item && (item[1].length + item[2].length.clamp(1, 4))
      !item.nil?
    end

    def scan_text(line, number)
      visible = strip_comments(line)
      @visible_lines[number] = visible

      heading = HEADING.match(visible)
      if heading && HEADING.match?(line)
        title = heading[2].sub(/[ \t]+#+[ \t]*\z/, '').strip
        record_heading(number, heading[1].length, title, section_tag(line))
      elsif visible.match?(/\A {0,3}\S/) && !THEMATIC_BREAK.match?(visible)
        @paragraph << [number, visible.strip, section_tag(line)]
      else
        @paragraph.clear
      end
    end

    def strip_comments(line)
      line.gsub(COMMENT_OR_CODE) do |token|
        next token if token.start_with?('`')

        @in_comment = !token.end_with?('-->')
        ''
      end
    end

    def section_tag(line)
      line[/[ \t]+#{SECTION_COMMENT.source}[ \t]*\z/, 1]
    end

    def record_setext_heading(underline)
      first_line = @paragraph.first[0]
      title = @paragraph.map { |entry| entry[1] }.join(' ')
      level = underline.start_with?('=') ? 1 : 2
      record_heading(first_line, level, title, @paragraph.last[2], @paragraph.last[0] + 1)
    end

    def record_heading(line, level, title, tag, end_line = line)
      role = SECTION_TAGS[tag] || SECTION_NAMES[title] if level == 2
      @headings << { line: line, end_line: end_line, level: level, title: title, role: role }
      @paragraph.clear
    end
  end
end
