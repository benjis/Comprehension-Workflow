# frozen_string_literal: true

require 'cgi'
require 'digest'
require 'json'
require_relative 'human_review_layout'
require_relative 'review_annotations'

module ComprehensionWorkflow
  # Presents a checked Focus Context beside the original offline review text.
  class TypedReviewFocus
    TEMPLATE = File.join(__dir__, 'typed_review_html.erb')
    STYLE = File.join(__dir__, 'typed_review_focus.css')
    SCRIPT = File.join(__dir__, 'typed_review_focus.js')
    LABELS = { 'agent_managed' => 'None', 'summary' => 'Summary', 'walkthrough' => 'Walkthrough' }.freeze
    FORM = {
      id: 'review-submission', legend: 'Design Review Decision', name: 'decision',
      submit_id: 'submit-review', status_id: 'review-submission-status',
      options: [
        { value: 'approve', label: 'Approve Design' },
        { value: 'feedback', label: 'Submit Feedback',
          field: { container: 'feedback-fields', id: 'overall-feedback', label: 'Overall feedback (optional)' } },
        { value: 'reject', label: 'Reject with Reason',
          field: { container: 'rejection-fields', id: 'review-reason', label: 'Rejection reason' } }
      ]
    }.freeze
    UNAVAILABLE = {
      'needs_context' => 'A recommendation needs more context.',
      'unlinked' => 'This rationale has no linked Logical Blocks.',
      'no_usable_block_recommendations' => 'The linked Blocks have no available recommendations.'
    }.freeze

    attr_reader :targets, :blocks, :submission_enabled

    # @param context [Hash] checked C2.5 Focus Context for the rendered draft
    # @param index [Hash] the checked A2 index for the same draft
    # @param submission_enabled [Boolean] whether to render the live decision form
    # @param overrides [Array<Hash>, nil] existing Selection for this Basis
    def initialize(context, index, submission_enabled: false, overrides: nil)
      @context = context
      @submission_enabled = submission_enabled
      @overrides = overrides
      @targets = context.fetch('targets')
      @by_id = @targets.to_h { |target| [target.fetch('target_id'), target] }
      @order = @by_id.keys.each_with_index.to_h
      @blocks = index.fetch('blocks')
      @rationales = index.fetch('rationales')
      @markers = @blocks.to_h { |block| [block.fetch('marker_line'), block.fetch('id')] }
      @titles = (@blocks + @rationales).to_h { |section| section.values_at('id', 'title') }
    end

    # @return [String] escaped choices for a new browser session
    def initial_focus = CGI.escapeHTML(JSON.generate(@overrides || []))

    # @param source [String] escaped, continuous pseudocode with its existing links
    # @param range [Range<Integer>] source lines inside the method fence
    # @return [String] intact code and a separate rail aligned to those lines
    def code(source, range)
      rail = range.filter_map do |line|
        id = @markers[line]
        control(id, line - range.begin + 1) if id
      end
      return "<pre><code>#{source}</code></pre>" if rail.empty?

      <<~HTML.strip
        <div class="focus-method review-code" style="--rows:#{range.size}">
          <pre class="focus-source" tabindex="0" aria-label="Pseudocode, horizontally scrollable"><code>#{source}</code></pre>
          <div class="focus-rail" aria-label="Block Focus levels">#{rail.join("\n")}</div>
        </div>
      HTML
    end

    # @param heading [String] escaped heading with the original Rationale anchor
    # @param id [String] indexed Rationale ID
    # @return [String] heading with its independent selector
    def rationale(heading, id)
      %(<div class="focus-rationale">#{heading}#{control(id)}</div>)
    end

    # @return [String] escaped browser identity for this exact recommendation basis
    def storage_identity
      escape(JSON.generate(@context.slice('design', 'policy_sha256', 'basis_sha256')))
    end

    # @return [String] trusted stylesheet for the standalone page
    def style
      HumanReviewLayout.style(File.read(STYLE, encoding: 'UTF-8') + (submission_enabled ? ReviewAnnotations.style : ''))
    end

    # @param headings [Hash] checked headings keyed by Design source line
    # @return [Array<Hash>] outline and nested Focus Targets in document order
    def outline(headings)
      items = headings.filter_map do |line, heading|
        next unless heading[:level] == 2

        sections = { pseudocode: @blocks, rationale: @rationales }.fetch(heading[:role], [])
        nodes = sections.map { |item| HumanReviewLayout.target_item(*item.values_at('id', 'title')) }
        { anchor: "section-#{line}", title: heading.fetch(:title), children: nodes }
      end
      items << { anchor: 'review-submission', title: 'Design Review Decision' } if submission_enabled
      items
    end

    # @return [String] trusted script for local overrides and evidence disclosure
    def script
      @script ||= (submission_enabled ? ReviewAnnotations.script : '') + File.read(SCRIPT, encoding: 'UTF-8')
    end

    # @return [String] CSP digest of the exact inline script
    def script_digest = Digest::SHA256.base64digest(script)

    # @param id [String] indexed target ID
    # @return [String] escaped target title
    def title(id) = escape(@titles.fetch(id))

    # @param level [String, nil] internal level or no recommendation
    # @return [String] user-facing level
    def label(level) = LABELS.fetch(level, 'Unselected')

    # @param target [Hash] checked target describing an unavailable recommendation
    # @return [String] explanation for the unavailable level
    def unavailable(target) = UNAVAILABLE.fetch(target.fetch('unavailable_reason'))

    private

    def control(id, row = nil)
      target = @by_id.fetch(id)
      level = target.dig('recommendation', 'level')
      grid_row = row ? %( style="grid-row:#{row}") : ''
      <<~HTML.strip
        <div class="focus-control" data-target-id="#{escape(id)}" data-target-type="#{target.fetch('target_type')}"
          data-target-order="#{@order.fetch(id)}"#{grid_row}>
          #{ReviewAnnotations.button(id) if submission_enabled}
          #{evidence_button(target, id)}
          <select id="focus-#{escape(id)}" data-recommendation="#{escape(level.to_s)}" aria-label="Focus for #{escape(id)}">
            #{level_options(level)}
          </select>
        </div>
      HTML
    end

    def level_options(recommended)
      options = LABELS.map do |level, label|
        %(<option value="#{level}"#{' selected' if level == recommended}>#{label}</option>)
      end
      options.unshift('<option value="" selected>Unselected</option>') unless recommended
      options.join
    end

    def evidence_button(target, id)
      partial = target.dig('recommendation', 'coverage') == 'partial'
      count = target.fetch('needs_context').length
      text = [partial ? '◐' : nil, count.positive? ? "?#{count}" : nil].compact
      title = [partial ? 'Partial recommendation' : 'Recommendation evidence']
      title << "#{count} open #{count == 1 ? 'question' : 'questions'}" if count.positive?
      <<~HTML.strip
        <button type="button" class="focus-evidence-button" data-evidence-for="#{escape(id)}" data-attention="#{!text.empty?}"
          aria-expanded="false" aria-controls="focus-evidence" aria-label="#{escape(id)} · #{title.join(' · ')}"
          title="#{title.join(' · ')}">#{text.empty? ? 'i' : text.join(' ')}</button>
      HTML
    end

    def escape(value) = CGI.escapeHTML(value)
  end
end
