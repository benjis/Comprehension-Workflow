# frozen_string_literal: true

require_relative 'review_submission'
require_relative 'review_html'
require_relative 'one_shot_review_server'

module ComprehensionWorkflow
  # Serves the pending Design Review through the shared one-shot transport.
  class ReviewServer
    MESSAGES = {
      'approved' => 'Design approval saved.',
      'feedback_submitted' => 'Design feedback saved. The Coding Agent must prepare the next minor revision.',
      'rejected' => 'Design rejection saved. The Coding Agent must revise the design before proceeding.'
    }.freeze

    # @param artifacts [Artifacts] target slice
    def initialize(artifacts)
      @artifacts = artifacts
      @submission = ReviewSubmission.new(artifacts)
    end

    # @param version [String] pending Design version
    # @param digest [String] saved Design SHA-256
    # @param open_browser [Boolean] whether to open the default browser
    # @return [Hash] the committed Workflow decision
    def run(version, digest, open_browser: false)
      design, markdown = checked_design(version, digest)
      html = ReviewHtml.render(markdown, DesignBlockIndex.build(design, markdown))
      OneShotReviewServer.new(html, title: 'Design Review') do |input|
        unless input.is_a?(Hash) && input['design'] == design
          raise OneShotReviewServer::RequestError,
                'Design Identity does not match this review. Reopen the current review.'
        end

        result = @submission.submit(input)
        ["#{MESSAGES.fetch(result.fetch('action'))} #{OneShotReviewServer::RESUME_HINT}", result]
      end.run(open_browser:)
    end

    private

    def checked_design(version, digest)
      state = @artifacts.status
      unless state.values_at('phase', 'action', 'version') == ['design_review', 'decide', version]
        raise ArtifactError, 'The requested design is not pending a decision'
      end

      design, markdown = @artifacts.store.read_design(version)
      unless state['design'] == design && design['sha256'] == digest
        raise ArtifactError, 'Design SHA-256 does not match the pending review'
      end

      [design, markdown]
    end
  end
end
