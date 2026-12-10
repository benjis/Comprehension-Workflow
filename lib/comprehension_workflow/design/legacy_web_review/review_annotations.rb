# frozen_string_literal: true

require 'cgi'
require 'json'
require_relative 'design_feedback'

module ComprehensionWorkflow
  # Renders annotation controls and source excerpts for the live Design Review.
  class ReviewAnnotations
    STYLE = File.join(__dir__, 'review_annotations.css')
    SCRIPT = File.join(__dir__, 'review_annotations.js')
    LABELS = {
      'new_concept' => 'New Concept', 'responsibility' => 'Responsibility',
      'data_structure' => 'Data Structure', 'data_flow' => 'Data Flow',
      'design_rationale' => 'Design Rationale', 'logical_block' => 'Logical Block'
    }.freeze

    # @param index [Hash] checked design index
    # @param lines [Array<String>] original draft source keyed by line number
    def initialize(index, lines)
      @targets = index.fetch('annotation_targets')
      @lines = lines
    end

    # @param id [String] stable target ID
    # @return [String] button that opens the editor for the target
    def self.button(id)
      escaped = CGI.escapeHTML(id)
      %(<button type="button" class="annotate" data-annotate="#{escaped}" aria-controls="annotation-panel" ) +
        %(aria-expanded="false" aria-label="Annotate #{escaped}" title="Annotate #{escaped}">＋</button>)
    end

    # @return [String] stylesheet for the live page
    def self.style = File.read(STYLE, encoding: 'UTF-8')

    # @return [String] script for draft annotations on the live page
    def self.script = File.read(SCRIPT, encoding: 'UTF-8')

    # @return [String] escaped JSON with target metadata and original excerpts
    def data
      rows = @targets.map do |target|
        first, last = target.fetch('range').values_at('start_line', 'end_line')
        excerpt = @lines[first..[last, first + 11].min].join("\n")
        excerpt += "\n…" if last > first + 11
        target.merge('label' => LABELS.fetch(target.fetch('target_type')), 'excerpt' => excerpt)
      end
      CGI.escapeHTML(JSON.generate(rows))
    end
  end
end
