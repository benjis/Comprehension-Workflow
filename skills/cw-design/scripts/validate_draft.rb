#!/usr/bin/env ruby
# frozen_string_literal: true

require 'optparse'

module CwDesign
  # Result object returned by DraftValidator#validate.
  class ValidationResult
    attr_reader :ok, :path, :sections, :issues

    def initialize(ok:, path:, sections:, issues:) # rubocop:disable Naming/MethodParameterName
      @ok = ok
      @path = path
      @sections = sections
      @issues = issues
    end
  end

  # Single-pass line scanner tracking fenced code blocks, headings, subsections, and HTML tags.
  class LineScanner
    ABSTRACT_TOKEN_PATTERN = /<(?:input|object|value)>|\b(?:TBD|TODO)\b/
    PLACEHOLDER_PATTERN = /\{\{[^}]+\}\}/
    MERMAID_KEYWORDS = %w[end class click style subgraph].freeze
    MERMAID_DIRECTIVES = %w[flowchart stateDiagram-v2].freeze
    MERMAID_UNQUOTED_LABEL = /\b[A-Za-z0-9_]+\s*\[(?!")[^\]\n]*[#()][^\]\n]*\]/
    MERMAID_RESERVED_NODE = /\A\s*(end|class|click|style|subgraph)\s*(?:\[|\{|\()/
    HTML_TAG_PATTERN = %r{<(/?)(details|summary)\b[^>]*>}i

    def scan(lines, issues)
      state = {
        fence_char: nil, fence_lang: '', mermaid_strict: false,
        headings: [], current_section: nil, current_subsection: nil,
        subsections: {}, tag_stack: []
      }
      lines.each_with_index { |line, idx| process_line(line, idx + 1, state, issues) }
      state
    end

    private

    def process_line(line, line_number, state, issues)
      check_placeholders(line, line_number, state, issues)
      return if toggle_fence?(line, state)

      return check_mermaid_line(line, line_number, state, issues) unless state[:fence_char].nil?

      record_structure(line, line_number, state)
      check_html_tags(line, line_number, state[:tag_stack], issues)
    end

    def toggle_fence?(line, state)
      match = /\A\s*(`{3,}|~{3,})([^\s]*)/.match(line)
      return false if match.nil?

      if state[:fence_char].nil?
        state[:fence_char] = match[1][0]
        state[:fence_lang] = match[2].to_s.downcase
        state[:mermaid_strict] = false
      elsif match[1][0] == state[:fence_char]
        state[:fence_char] = nil
        state[:fence_lang] = ''
        state[:mermaid_strict] = false
      end
      true
    end

    def record_structure(line, line_number, state)
      if (heading_match = /\A##\s+(.+?)\s*\z/.match(line))
        state[:headings] << { title: heading_match[1], line: line_number }
        state[:current_section] = heading_match[1]
        state[:current_subsection] = nil
      elsif (sub_match = /\A###\s+(.+?)\s*\z/.match(line)) && !state[:current_section].nil?
        key = [state[:current_section], sub_match[1]]
        state[:current_subsection] = key
        state[:subsections][key] = { line: line_number, lines: [] }
      elsif !state[:current_subsection].nil?
        record_subsection_line(state, line)
      end
    end

    def record_subsection_line(state, line)
      if line.strip.start_with?('<details>')
        state[:current_subsection] = nil
        return
      end

      state[:subsections][state[:current_subsection]][:lines] << line
    end

    def check_placeholders(line, line_number, state, issues)
      if (placeholder = PLACEHOLDER_PATTERN.match(line))
        issues << { line: line_number, message: "Unfilled template placeholder \"#{placeholder[0]}\"." }
      end
      return unless state[:current_section] == 'Sketch & Data'

      token = ABSTRACT_TOKEN_PATTERN.match(line)
      return if token.nil?

      issues << { line: line_number, message: "Prohibited abstract placeholder \"#{token[0]}\" in Sketch & Data." }
    end

    def check_mermaid_line(line, line_number, state, issues)
      return if state[:fence_lang] != 'mermaid'

      stripped = line.strip
      state[:mermaid_strict] = true if MERMAID_DIRECTIVES.any? { |dir| stripped.start_with?(dir) }
      return unless state[:mermaid_strict]

      if MERMAID_UNQUOTED_LABEL.match?(line)
        issues << { line: line_number, message: 'Mermaid node label with # or () must be double-quoted.' }
      end
      reserved = MERMAID_RESERVED_NODE.match(line)
      return unless !reserved.nil? && MERMAID_KEYWORDS.include?(reserved[1])

      issues << { line: line_number, message: "Mermaid reserved keyword \"#{reserved[1]}\" used as node ID." }
    end

    def check_html_tags(line, line_number, tag_stack, issues)
      line.scan(HTML_TAG_PATTERN) do |closing, tag_name|
        name = tag_name.downcase
        if closing.empty?
          tag_stack << { name: name, line: line_number }
        elsif tag_stack.any? && tag_stack.last[:name] == name
          tag_stack.pop
        else
          issues << { line: line_number, message: "Unbalanced </#{name}> tag." }
        end
      end
    end
  end

  # Validates a standalone cw-design Markdown draft using Ruby stdlib only.
  class DraftValidator
    REQUIRED_SECTIONS = [
      'Goal & Scope',
      'Usage',
      'Sketch & Data',
      'Rules & Edge Cases',
      'Assumptions & Trade-offs'
    ].freeze

    REQUIRED_SUBSECTIONS = {
      'Sketch & Data' => ['Existing Touchpoints & Dependencies'],
      'Rules & Edge Cases' => ['Core Invariants', 'Product-Decision Edge Cases'],
      'Assumptions & Trade-offs' => ['Assumptions', 'One-Way Door Trade-offs']
    }.freeze

    class << self
      def run_cli(argv)
        draft_path, project_root = parse_args(argv)
        result = new.validate(draft_path, project_root: project_root)
        if result.ok
          puts "[cw-design:validate] OK: #{result.path} (#{result.sections} sections, 0 issues)"
          return 0
        end

        warn format_errors(result.path, result.issues)
        1
      rescue OptionParser::ParseError, ArgumentError => e
        warn "[cw-design:validate] FAILED: #{e.message}"
        1
      end

      private

      def parse_args(argv)
        project_root = nil
        parser = OptionParser.new do |opts|
          opts.banner = 'Usage: validate_draft.rb <draft_path> [--project DIR]'
          opts.on('--project DIR', 'Project root for path containment check') { |dir| project_root = dir }
        end
        remaining = parser.parse(argv.dup)
        raise ArgumentError, 'Expected exactly one <draft_path> argument.' if remaining.length != 1

        [remaining.first, project_root]
      end

      def format_errors(path, issues)
        lines = ["[cw-design:validate] FAILED (#{issues.length} issues) in #{path}:"]
        issues.each_with_index do |issue, index|
          location = issue[:line].nil? ? 'File' : "Line #{issue[:line]}"
          lines << "  #{index + 1}. #{location}: #{issue[:message]}"
        end
        lines << 'Fix the issues above and re-run validate_draft.rb.'
        lines.join("\n")
      end
    end

    def validate(draft_path, project_root: nil)
      issues = []
      resolved_path, raw_bytes = validate_file_access(draft_path, project_root, issues)
      return ValidationResult.new(ok: false, path: draft_path, sections: 0, issues: issues) if issues.any?

      text = validate_utf8_content(raw_bytes, issues)
      return ValidationResult.new(ok: false, path: draft_path, sections: 0, issues: issues) if issues.any?

      check_document(text, issues)
      display_path = relative_display_path(resolved_path, project_root, draft_path)
      ValidationResult.new(ok: issues.empty?, path: display_path, sections: REQUIRED_SECTIONS.length, issues: issues)
    end

    private

    def validate_file_access(draft_path, project_root, issues)
      if draft_path.nil? || draft_path.to_s.strip.empty?
        issues << { line: nil, message: 'Draft path must be non-empty.' }
        return [nil, nil]
      end

      full_path = resolve_candidate_path(draft_path, project_root)
      if !project_root.nil? && !inside_project?(full_path, project_root)
        issues << { line: nil, message: "Draft path resolves outside project root: #{draft_path}" }
        return [nil, nil]
      end

      [full_path, read_raw_file(full_path, issues)]
    end

    def resolve_candidate_path(draft_path, project_root)
      base = project_root.nil? ? Dir.pwd : File.expand_path(project_root)
      expanded = File.expand_path(draft_path, base)
      return File.realpath(expanded) if File.exist?(expanded)

      expanded
    rescue SystemCallError
      File.expand_path(draft_path, base)
    end

    def inside_project?(full_path, project_root)
      root_real = File.realpath(File.expand_path(project_root))
      full_path == root_real || full_path.start_with?("#{root_real}/")
    rescue SystemCallError
      false
    end

    def read_raw_file(full_path, issues)
      unless File.file?(full_path)
        issues << { line: nil, message: "Draft file not found or unreadable: #{full_path}" }
        return nil
      end

      File.binread(full_path)
    rescue SystemCallError => e
      issues << { line: nil, message: "Could not read draft file: #{e.message}" }
      nil
    end

    def validate_utf8_content(raw_bytes, issues)
      text = raw_bytes.dup.force_encoding(Encoding::UTF_8)
      unless text.valid_encoding?
        issues << { line: nil, message: 'Draft file contains invalid UTF-8 byte sequences.' }
        return ''
      end

      if text.strip.empty?
        issues << { line: nil, message: 'Draft file is empty.' }
        return ''
      end

      text
    end

    def check_document(text, issues)
      lines = text.lines.map(&:chomp)
      state = LineScanner.new.scan(lines, issues)
      check_h1(lines, issues)
      check_sections(state[:headings], issues)
      check_subsections(state[:subsections], issues)
      check_tag_balance(state[:tag_stack], issues)
    end

    def check_h1(lines, issues)
      first_idx = lines.find_index { |line| !line.strip.empty? }
      first_line = first_idx.nil? ? '' : lines[first_idx]
      return if /\A#\s+\S/.match?(first_line)

      issues << { line: first_idx.nil? ? 1 : first_idx + 1,
                  message: 'Draft must start with an H1 heading (# <non-empty title>).' }
    end

    def check_sections(headings, issues)
      titles = headings.map { |heading| heading[:title] }
      extra = titles - REQUIRED_SECTIONS
      if extra.any?
        first_extra = headings.find { |heading| extra.include?(heading[:title]) }
        issues << { line: first_extra[:line], message: "Unexpected top-level section(s): #{extra.join(', ')}." }
      end
      return if titles == REQUIRED_SECTIONS

      issues << { line: first_section_mismatch_line(headings),
                  message: "Missing or out-of-order section — expected order: #{REQUIRED_SECTIONS.join(' -> ')}." }
    end

    def first_section_mismatch_line(headings)
      headings.each_with_index do |heading, index|
        return heading[:line] if heading[:title] != REQUIRED_SECTIONS[index]
      end
      nil
    end

    def check_subsections(subsections, issues)
      REQUIRED_SUBSECTIONS.each do |section, required_names|
        required_names.each { |name| verify_single_subsection(section, name, subsections, issues) }
      end
    end

    def verify_single_subsection(section, expected_name, subsections, issues)
      entry = subsections.find { |(sec, title), _data| sec == section && title.start_with?(expected_name) }
      if entry.nil?
        msg = "Missing required subsection \"### #{expected_name}\" under \"## #{section}\"."
        issues << { line: nil, message: msg }
        return
      end

      return if valid_subsection_body?(entry[1][:lines])

      msg = "Subsection \"### #{expected_name}\" must contain a table, bullet item, or \"None —\" escape hatch."
      issues << { line: entry[1][:line], message: msg }
    end

    def valid_subsection_body?(lines)
      lines.any? do |line|
        stripped = line.strip
        stripped.start_with?('- ', '* ', '|') || stripped.include?('None —')
      end
    end

    def check_tag_balance(tag_stack, issues)
      tag_stack.each do |entry|
        issues << {
          line: entry[:line],
          message: "Unclosed <#{entry[:name]}> tag. Close every Agent Guardrails block with </#{entry[:name]}>."
        }
      end
    end

    def relative_display_path(resolved_path, project_root, fallback)
      return fallback if project_root.nil? || resolved_path.nil?

      root_real = File.realpath(File.expand_path(project_root))
      resolved_path.delete_prefix("#{root_real}/")
    rescue SystemCallError
      fallback
    end
  end
end

exit(CwDesign::DraftValidator.run_cli(ARGV)) if __FILE__ == $PROGRAM_NAME
