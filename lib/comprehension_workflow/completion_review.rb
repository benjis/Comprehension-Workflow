# frozen_string_literal: true

require 'cgi'
require 'erb'
require_relative 'artifacts'
require_relative 'code_aligned_explanation'
require_relative 'comprehension_delivery'
require_relative 'comprehension_feedback'
require_relative 'completion_source'
require_relative 'human_review_layout'
require_relative 'focus_exchange'
require_relative 'one_shot_review_server'

module ComprehensionWorkflow
  # Reads the completed candidate, renders its code review and accepts optional feedback.
  class CompletionReview
    include RecordFields

    TEMPLATE = File.join(__dir__, 'completion_review.erb')
    STYLE = File.join(__dir__, 'completion_review.css')
    SCRIPT = File.join(__dir__, 'completion_review.js')
    COVERAGE_LABELS = {
      'directly_tested' => 'Directly tested',
      'verified_another_way' => 'Verified another way',
      'uncovered' => 'Uncovered'
    }.freeze

    # @param artifacts [Artifacts] completed target slice
    # @param explanation [String, nil] exact bytes of a separate code-aligned artifact
    def initialize(artifacts, explanation: nil)
      @artifacts = artifacts
      @store = artifacts.store
      @checks = RecordChecks.new(@store)
      @feedback = ComprehensionFeedback.new(@store)
      @discoveries = ImplementationDiscoveries.new(artifacts)
      @explanation = explanation
    end

    # @param version [String] completed Design version
    # @param sha [String] expected digest of that Design
    # @return [String] standalone Completion HTML
    def html(version, sha)
      render(read(version, sha), interactive: false)
    end

    # @param version [String] completed Design version
    # @param sha [String] expected digest of that Design
    # @return [Hash] acknowledgement status for the exact review
    def feedback(version, sha)
      identity = read(version, sha).fetch('identity')
      latest = @feedback.latest(identity)
      { 'review' => identity, 'status' => latest&.dig('record', 'response') || 'not_acknowledged',
        'latest' => latest }
    end

    # @param version [String] completed Design version
    # @param sha [String] expected digest of that Design
    # @param open_browser [Boolean] launch review in the default browser
    # @return [Hash] saved feedback
    def serve(version, sha, open_browser: false)
      review = read(version, sha)
      identity = review.fetch('identity')
      assert(identity['explanation_sha256'], 'A checked code-aligned explanation is required to start this review')
      targets = review.fetch('targets')
      has_discoveries = targets.any? { |target| target['target_type'] == ImplementationDiscoveries::TYPE }
      assert(has_discoveries || targets.none? { |target| target.key?('gap') },
             'Resolve code-aligned explanation gaps before starting this review')
      OneShotReviewServer.new(render(review, interactive: true), title: 'Implementation Review') do |input|
        assert(input.is_a?(Hash) && input['review'] == identity, 'This feedback does not match the presented review')
        result = @feedback.submit(input) { read(version, sha).fetch('identity') }
        ['Feedback recorded. The Coding Agent will continue.', result]
      end.run(open_browser:)
    end

    private

    def read(version, sha)
      @artifacts.resume
      completion = @checks.check('completion.json')
      design = completion.fetch('design')
      assert(design.values_at('version', 'sha256') == [version, sha], 'Review does not match the completed Design')
      attempt, report_path = completion.values_at('implementation', 'verification')
      implementation = @checks.check(attempt)
      focus = FocusExchange.new(@artifacts).read(version, sha)
      focus = @discoveries.extend_focus(attempt, focus)
      detail = explanation(attempt, report_path, implementation, focus)
      identity = { 'design' => design, 'implementation' => attempt,
                   'source_sha256' => PolicySnapshot.digest(implementation.fetch('source')),
                   'explanation_sha256' => detail['sha256'] }
      report = @checks.check(report_path)
      coverage = TargetCoverage.new(@store, report_path, report, implementation, focus).read
      {
        'identity' => identity, 'title' => @store.record('slice.json').fetch('title'),
        'functional' => report.fetch('result'), 'targets' => detail.fetch('targets'), 'coverage' => coverage,
        'coverage_recorded' => report.key?('target_coverage')
      }
    end

    def explanation(attempt, report, implementation, focus)
      model = CodeAlignedExplanation.new(@store, attempt, implementation, focus, report)
      return captured_explanation(model, implementation) if implementation.dig('comprehension', 'capture')
      return model.read(@explanation) if @explanation

      ref = implementation.dig('comprehension', 'code_aligned')
      return model.read_artifact(ref) if ref

      gaps(focus, 'This attempt has no code-aligned explanation.')
    rescue ArtifactError => e
      gaps(focus, e.message)
    end

    def captured_explanation(model, implementation)
      ref = implementation.fetch('comprehension').fetch('code_aligned')
      if @explanation
        assert(Digest::SHA256.hexdigest(@explanation) == ref['sha256'],
               'External explanation does not match the finalized capture')
      end
      detail = model.read_artifact(ref)
      version, sha = implementation.fetch('design').values_at('version', 'sha256')
      checks = ComprehensionDelivery.new(@artifacts).read(version, sha).dig('comprehension_delivery', 'targets')
      fields = CodeAlignedExplanation::FIELDS
      statuses = checks.to_h { |check| [check.values_at(*fields), check] }
      detail.merge('targets' => detail.fetch('targets').map { |target| verified_target(target, statuses, fields) })
    end

    def verified_target(target, statuses, fields)
      return target if target.key?('gap')

      check = statuses.fetch(target.values_at(*fields))
      return target if check['status'] == 'delivered'

      target.slice(*fields, 'level', 'title', 'related')
            .merge('gap' => "Explanation not independently verified. #{check['gap']}")
    end

    def gaps(focus, message)
      goals = focus.fetch('effective_focus') || []
      targets = goals.filter_map do |target|
        next unless CodeAlignedExplanation::LEVELS.include?(target['level'])

        target.slice('target_type', 'target_id', 'level', 'title', 'related').merge('gap' => message)
      end
      { 'targets' => targets }
    end

    def render(review, interactive:)
      style = HumanReviewLayout.style(File.read(STYLE, encoding: 'UTF-8'))
      script = interactive ? File.read(SCRIPT) : nil
      rendered = {}
      ERB.new(File.read(TEMPLATE), trim_mode: '-').result(binding)
    end

    def escape(value) = CGI.escapeHTML(value.to_s)

    def design_prose(text)
      escape(text).gsub(/`([^`\n]+)`/, '<code>\1</code>')
    end

    def reference(item)
      path, first, last = item.values_at('path', 'start_line', 'end_line')
      first == last ? "#{path}:#{first}" : "#{path}:#{first}–#{last}"
    end

    def source_anchor(target_id, line, index)
      "#{target_id}-code-#{index}-L#{line}"
    end

    def related_excerpt(excerpt, target, rendered)
      target.fetch('related').each do |id|
        ranges = rendered.fetch(id, [])
        previous = ranges.find do |range, _index|
          range.values_at('path', 'sha256') == excerpt.values_at('path', 'sha256') &&
            range['start_line'] <= excerpt['start_line'] && range['end_line'] >= excerpt['end_line']
        end
        return source_anchor(id, excerpt.fetch('start_line'), previous.last) if previous
      end
      nil
    end

    def excerpt_notes(target, excerpt)
      notes = target.fetch('notes').select do |note|
        note['path'] == excerpt['path'] && note.fetch('line').between?(*excerpt.values_at('start_line', 'end_line'))
      end
      notes.group_by { |note| note.fetch('line') }
    end

    def completion_subtitle(review)
      identity = review.fetch('identity')
      "#{identity.dig('design', 'version')} · Final attempt #{File.basename(identity.fetch('implementation'), '.json')}"
    end

    def completion_outline(targets, interactive:)
      groups = { 'logical_block' => 'Logical Blocks', 'design_rationale' => 'Design Rationales',
                 ImplementationDiscoveries::TYPE => 'Implementation Discoveries' }
      items = [{ title: 'Overview', anchor: 'review-overview' }]
      groups.each do |type, title|
        children = targets.filter_map do |target|
          next unless target['target_type'] == type

          id = target.fetch('target_id')
          HumanReviewLayout.target_item(id, target.fetch('title', id))
        end
        items << { title:, children: } unless children.empty?
      end
      anchor = interactive ? 'comprehension-review' : 'human-understanding'
      items << { title: 'Human Understanding Review', anchor: }
    end

    def completion_form(identity)
      {
        id: 'comprehension-review', legend: 'Human Understanding Review', name: 'response', identity:,
        status_id: 'feedback-status',
        options: ComprehensionFeedback::OPTIONS.map { |value, label| { value:, label: } },
        field: { container: 'feedback-text', id: 'feedback', label: 'Question or concern' }
      }
    end
  end
end
