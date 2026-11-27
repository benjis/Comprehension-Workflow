# frozen_string_literal: true

require 'cgi'
require 'digest'
require 'erb'
require 'json'
require_relative 'design_recommendation_query'
require_relative 'policy_snapshot'

module ComprehensionWorkflow
  # Prepares and renders the optional Focus controls for a pending design review.
  class ReviewFocus
    SCRIPT = File.join(__dir__, 'review_focus.js')
    PANEL = File.join(__dir__, 'review_focus.erb')
    LABELS = { 'walkthrough' => 'Walkthrough', 'summary' => 'Summary', 'agent_managed' => 'Agent Managed' }.freeze

    # @param artifacts [Artifacts] access to the current review
    # @param index [Hash] the checked design index
    # @param assessments [Hash] input to B3
    # @return [ReviewFocus] renderer for the checked presentation
    def self.for_design(artifacts, index, assessments)
      version = index.fetch('design').fetch('version')
      unless artifacts.status.values_at('phase', 'action', 'version') == ['design_review', 'decide', version]
        raise ArtifactError, 'Focus controls require the requested design to be pending a decision'
      end

      recommendations, policy = DesignRecommendationQuery.resolve(artifacts, index, assessments)
      new(index, recommendations, policy)
    end

    def initialize(index, recommendations, policy)
      @design = index.fetch('design')
      @blocks = index.fetch('blocks')
      @recommendations = recommendations.fetch('blocks').to_h { |result| [result.fetch('block_id'), result] }
      @policy_source = policy.fetch('policy_source')
      @policy_digest = policy.fetch('policy_sha256') || PolicySnapshot.digest(policy.fetch('policy'))
    end

    # @param marker [String] the already escaped marker prefix
    # @param block [Hash] the indexed Logical Block
    # @return [String] marker with the original ID as a button
    def trigger(marker, block)
      id = block.fetch('id')
      marker.sub(/\A([ \t]*)#{Regexp.escape(id)}/) do
        indent = Regexp.last_match(1)
        "#{indent}<button type=\"button\" class=\"focus-trigger\" aria-label=\"Focus for #{id}\" " \
          "aria-controls=\"focus-panel\" aria-expanded=\"false\" title=\"Choose Focus for #{id}\">#{id}</button>"
      end
    end

    # @return [String] trusted script that controls the offline panel
    def script
      @script ||= File.read(SCRIPT, encoding: 'UTF-8')
    end

    # @return [String] CSP directive authorizing exactly the embedded script
    def script_policy
      "'sha256-#{Digest::SHA256.base64digest(script)}'"
    end

    # @return [String] panel and escaped B3 evidence for each indexed Block
    def panel
      ERB.new(File.read(PANEL, encoding: 'UTF-8'), trim_mode: '-').result(binding)
    end

    private

    def storage_identity
      escape(JSON.generate([1, @design.values_at('slice_id', 'version', 'path', 'sha256'), @policy_digest]))
    end

    def escape(text)
      CGI.escapeHTML(text)
    end
  end
end
