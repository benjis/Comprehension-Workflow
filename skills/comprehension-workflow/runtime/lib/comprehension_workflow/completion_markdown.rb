# frozen_string_literal: true

require 'uri'

module ComprehensionWorkflow
  # Formats the checked Completion Review for offline reading.
  class CompletionMarkdown
    GROUPS = { 'logical_block' => 'Logical Blocks', 'design_rationale' => 'Design Rationales',
               'implementation_discovery' => 'Implementation Discoveries' }.freeze
    LANGUAGES = { '.rb' => 'ruby', '.rake' => 'ruby', 'Gemfile' => 'ruby', 'Rakefile' => 'ruby',
                  '.js' => 'javascript', '.jsx' => 'jsx', '.ts' => 'typescript', '.tsx' => 'tsx',
                  '.py' => 'python', '.sh' => 'bash', '.go' => 'go', '.rs' => 'rust',
                  '.java' => 'java', '.kt' => 'kotlin', '.swift' => 'swift', '.cs' => 'csharp',
                  '.c' => 'c', '.h' => 'c', '.cpp' => 'cpp', '.sql' => 'sql',
                  '.html' => 'html', '.css' => 'css', '.json' => 'json', '.toml' => 'toml',
                  '.yml' => 'yaml', '.yaml' => 'yaml', '.md' => 'markdown', 'Dockerfile' => 'dockerfile' }.freeze

    # @param review [Hash] the same checked content used by the HTML review, with its verification report
    # @param history [Hash] earlier checked verification reports keyed by slice-relative path
    def initialize(review, history)
      @review = review
      @history = history
      @targets = review.fetch('targets')
    end

    # @return [String] standalone walkthrough with artifact-relative evidence links
    def render
      excerpts = {}
      groups = @targets.group_by { |target| target.fetch('target_type') }.flat_map do |type, targets|
        ["## #{GROUPS.fetch(type) { label(type) }}", *targets.flat_map { |target| target_sections(target, excerpts) }]
      end
      sections = ["# #{prose(@review.fetch('title'))}", *overview, *groups, *verification]
      "#{sections.join("\n\n")}\n"
    end

    private

    def overview
      rows = identity_rows
      gaps = @targets.count { |target| target.key?('gap') }
      rows << "- **Explanations available:** #{@targets.size - gaps} of #{@targets.size} requested targets"
      rows << '- **Coverage:** No target coverage recorded.' unless @review.fetch('coverage_recorded')
      sections = ['## Overview', rows.join("\n")]
      if @targets.empty?
        sections << 'No Summary or Walkthrough targets are available in this review.'
        sections << prose(@review.fetch('explanation_gap')) if @review['explanation_gap']
      end
      sections
    end

    def identity_rows
      identity = @review.fetch('identity')
      design = identity.fetch('design')
      verified = label_link(@review.fetch('report_path'), label(@review.fetch('functional')))
      rows = ["- **Approved Design:** #{label_link(design.fetch('path'), design.fetch('version'))}",
              "- **Design SHA-256:** #{span(design.fetch('sha256'))}",
              "- **Implementation attempt:** #{link(identity.fetch('implementation'))}",
              "- **Source Identity SHA-256:** #{span(identity.fetch('source_sha256'))}",
              "- **Candidate source:** #{source_description(@review.fetch('source'))}",
              "- **Independent Verification:** #{verified}"]
      if identity['explanation_sha256']
        rows << "- **Explanation SHA-256:** #{span(identity.fetch('explanation_sha256'))}"
      end
      rows
    end

    def source_description(source)
      return "Git commit #{span(source.fetch('commit'))}" if source.fetch('kind') == 'git_commit'

      path, digest = source.fetch('snapshot').values_at('path', 'sha256')
      "File manifest with retained snapshot #{span(path)} (SHA-256 #{span(digest)})"
    end

    def target_sections(target, excerpts)
      id = target.fetch('target_id')
      sections = [%(<a name="#{anchor(id)}"></a>\n### #{id} · #{prose(target.fetch('title', id))}),
                  "**Detail level:** #{label(target.fetch('level'))}"]
      sections.concat(design_content(target))
      if target['gap']
        status = target['gap_status'] ? " (#{label(target.fetch('gap_status'))})" : ''
        sections << "**Explanation gap#{status}:** #{prose(target.fetch('gap'))}"
      else
        sections.concat(explanation(target, excerpts))
      end
      related = target.fetch('related', []).map { |reference| related_link(reference) }
      sections << "**Related:** #{related.join(', ')}" unless related.empty?
      sections.concat(coverage(target))
    end

    def explanation(target, excerpts)
      heading = target['target_type'] == 'design_rationale' ? '#### Why this approach' : '#### Implemented behavior'
      sections = [heading]
      sections << prose(target.fetch('overview'))
      sections << '#### Verified source excerpts'
      target.fetch('excerpts').each { |excerpt| sections.concat(source_excerpt(target, excerpt, excerpts)) }
      sections.concat(teaching_notes(target), example(target))
      sections << '#### Linked evidence' << target.fetch('evidence').map { |item| evidence(item) }.join("\n")
    end

    def design_content(target)
      return ["**Design context unavailable:** #{prose(target.fetch('design_gap'))}"] if target['design_gap']

      case target.fetch('target_type')
      when 'logical_block'
        ['#### Approved behavioral pseudocode', fence(target.fetch('design_text'), 'text')]
      when 'design_rationale'
        ['#### Approved design decision', target.fetch('design_text').strip.gsub(/[<>]/) { |char| "\\#{char}" }]
      when 'implementation_discovery'
        ['#### Relationship to the Approved Design', prose(target.fetch('comparison'))]
      else []
      end
    end

    def source_excerpt(target, excerpt, excerpts)
      key = excerpt.values_at('path', 'sha256', 'start_line', 'end_line')
      path, _, first, last = key
      reference = location(path, first, last)
      return ["[#{reference}](##{excerpts.fetch(key)})"] if excerpts.key?(key)

      id = "#{anchor(target.fetch('target_id'))}-excerpt-#{excerpts.size + 1}"
      excerpts[key] = id
      language = LANGUAGES.fetch(File.basename(path)) { LANGUAGES.fetch(File.extname(path).downcase, '') }
      [%(<a name="#{id}"></a>\n#{reference}), fence(excerpt.fetch('code'), language)]
    end

    def teaching_notes(target)
      notes = target.fetch('notes')
      return [] if notes.empty?

      rows = notes.map do |note|
        "- #{location(*note.values_at('path', 'line'))} · #{prose(note.fetch('text'))}"
      end
      ['#### Teaching notes', rows.join("\n")]
    end

    def example(target)
      example = target['example']
      return [] unless example

      trace = example.fetch('steps').each_with_index.map { |step, index| "#{index + 1}. #{prose(step)}" }
      sections = ["#### #{label(example.fetch('kind'))} trace", trace.join("\n")]
      if (reference = example['evidence']) && example.fetch('kind') == 'executed'
        sections << "Recorded in #{link(reference.fetch('record'))} · #{span(reference.fetch('id'))}."
      end
      sections
    end

    def coverage(target)
      row = @review.fetch('coverage')[target.values_at('target_type', 'target_id')]
      return ['**Coverage:** No coverage recorded for this target.'] unless row&.fetch('recorded')

      sections = ["**Coverage · #{label(row.fetch('status'))}:** #{prose(row.fetch('note'))}"]
      if (item = row['evidence'])
        sections << evidence(item.merge('record' => item.fetch('report')))
      end
      sections
    end

    def verification
      report = @review.fetch('report')
      rows = report.fetch('requirements_results').map do |item|
        "- #{span(item.fetch('requirement_id'))} · #{label(item.fetch('status'))} · " \
          "#{prose(item.fetch('summary'))}#{evidence_ids(item)}"
      end
      checks = report.values_at('checks', 'test_runs').flatten.map { |item| evidence(item) }
      ['## Independent Verification', prose(report.fetch('design_review')),
       '### Requirement results', rows.join("\n"), '### Recorded checks and test runs', checks.join("\n"),
       '### Findings and follow-ups', *findings].reject(&:empty?)
    end

    def findings
      reports = @history.merge(@review.fetch('report_path') => @review.fetch('report'))
      sections = reports.filter_map do |path, report|
        rows = report.fetch('findings').map { |item| finding(item) }
        rows.concat(report.fetch('follow_up').map do |item|
          "- #{span(item.fetch('finding_id'))} · #{label(item.fetch('status'))} · #{link(item.fetch('report'))} · " \
            "Repair #{link(item.fetch('repair'))}#{evidence_ids(item)}"
        end)
        [link(path), rows.join("\n")] unless rows.empty?
      end
      sections.empty? ? ['No findings recorded for this Approved Design.'] : sections.flatten
    end

    def finding(item)
      "- #{span(item.fetch('id'))} · #{label(item.fetch('category'))} · #{prose(item.fetch('description'))}" \
        "#{finding_location(item)}#{evidence_ids(item)}"
    end

    def finding_location(item)
      return " · #{prose(item.fetch('design_location'))}" if item['design_location']

      " · #{item.fetch('requirement_ids').map { |id| span(id) }.join(', ')}"
    end

    def evidence(item)
      if item.key?('category') && item.key?('evidence_ids') && item.key?('record')
        return "#{finding(item)} · #{link(item.fetch('record'))}"
      end

      details = evidence_details(item)
      paths = [item['record'], item['output'] || item['evidence']].compact
      details.concat(paths.map { |path| link(path) })
      "- #{details.join(' · ')}"
    end

    def evidence_details(item)
      details = [span(item.fetch('id'))]
      details.concat(item.values_at('result', 'description').compact.map { |value| prose(value) })
      if (test_case = item['test_case'])
        details << "#{prose(test_case.fetch('name'))} (#{span(test_case.fetch('path'))})"
      end
      details << run_result(item) if item.key?('exit_code')
      details << location(*item.fetch('source_location').values_at('path', 'line')) if item['source_location']
      details
    end

    def run_result(item)
      counts = %w[passed failed skipped].map { |key| "#{key} #{item[key] || 'unknown'}" }
      details = ["exit #{item.fetch('exit_code')}", *counts]
      details << prose(item['counts_note']) if item['counts_note']
      details.join(', ')
    end

    def evidence_ids(item)
      ids = item.fetch('evidence_ids')
      " · Evidence #{ids.map { |id| span(id) }.join(', ')}" unless ids.empty?
    end

    def related_link(id)
      return span(id) unless @targets.any? { |target| target.fetch('target_id') == id }

      "[#{span(id)}](##{anchor(id)})"
    end

    def anchor(id) = "target-#{id.downcase}"
    def label(value) = value.tr('_', ' ').capitalize

    def location(path, first, last = first)
      return span(path) unless first

      span("#{path}:#{first}#{"–#{last}" if first != last}")
    end

    def link(path) = "[#{span(path)}](#{escaped_path(path)})"
    def label_link(path, text) = "[#{prose(text)}](#{escaped_path(path)})"
    def escaped_path(path) = URI::DEFAULT_PARSER.escape(path, %r{[^A-Za-z0-9._~/-]})

    def prose(text)
      text.split.join(' ').gsub(/[\\`*_\[\]<>!&]/) { |char| "\\#{char}" }
    end

    def span(text)
      tick = '`' * (text.scan(/`+/).map(&:length).max.to_i + 1)
      "#{tick} #{text} #{tick}"
    end

    def fence(text, language)
      delimiter = '`' * [3, text.scan(/`+/).map(&:length).max.to_i + 1].max
      "#{delimiter}#{language}\n#{text}#{"\n" unless text.end_with?("\n")}#{delimiter}"
    end
  end
end
