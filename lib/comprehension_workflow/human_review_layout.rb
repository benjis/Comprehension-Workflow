# frozen_string_literal: true

require 'cgi'
require 'erb'
require 'json'

module ComprehensionWorkflow
  # Shared shell, outline and decision form for the typed human review pages.
  module HumanReviewLayout
    module_function

    # @param title [String] review stage name
    # @param subtitle [String] version and stage information
    # @param outline [Array<Hash>] title, anchor and optional children for each outline item
    # @param content [String] rendered stage content
    # @return [String] shared review shell
    def wrap(title:, subtitle:, outline:, content:)
      template('human_review_layout').result(binding)
    end

    # @param stage_style [String] page-specific CSS
    # @return [String] shared theme followed by page-specific rules
    def style(stage_style)
      File.read(File.join(__dir__, 'human_review.css'), encoding: 'UTF-8') + stage_style
    end

    # @param form [Hash] IDs, labels, radio options and conditional text fields for this stage
    # @return [String] review form markup
    def decision_form(form)
      template('human_review_form').result(binding)
    end

    def outline_items(items)
      template('human_review_outline').result(binding)
    end

    def field_text(field)
      template('human_review_field').result(binding)
    end

    # @param id [String] typed Focus Target ID
    # @param title [String] visible target title
    # @return [Hash] outline item linked to its original ID
    def target_item(id, title)
      { anchor: id, title:, short: id.sub(/\A(?:BLOCK|RATIONALE)-/) { |prefix| "#{prefix[0]}-" } }
    end

    def escape(value) = CGI.escapeHTML(value.to_s)

    def template(name)
      ERB.new(File.read(File.join(__dir__, "#{name}.erb"), encoding: 'UTF-8'),
              trim_mode: '-', eoutvar: "_#{name}_html")
    end
  end
end
