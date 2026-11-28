# frozen_string_literal: true

require_relative 'review_submission'
require_relative 'one_shot_review_server'

module ComprehensionWorkflow
  # Serves the pending Design Review through the shared one-shot transport.
  class ReviewServer
    MESSAGES = {
      'approved' => 'Design approval saved.',
      'clarification_required' => 'Your clarification question was saved. The Coding Agent still needs to answer it.',
      'rejected' => 'Design rejection saved. The Coding Agent must revise the design before proceeding.'
    }.freeze
    RESUME_HINT = 'If the Coding Agent does not continue automatically, return to your conversation and say ' \
                  '“Resume Comprehension Workflow”.'

    # @param artifacts [Artifacts] target slice
    # @param replace [String, nil] expected Focus Selection digest if replacement was explicitly authorized
    def initialize(artifacts, replace: nil)
      @exchange = FocusExchange.new(artifacts)
      @submission = ReviewSubmission.new(artifacts)
      @replace = replace
    end

    # @param version [String] pending Design version
    # @param digest [String] saved Design SHA-256
    # @param open_browser [Boolean] whether to open the default browser
    # @return [Hash] the committed Workflow decision or clarification record
    def run(version, digest, open_browser: false)
      @html = @exchange.render(version, digest, submission_enabled: true) { |identity| @identity = identity }
      OneShotReviewServer.new(@html, title: 'Design Review') do |input|
        verify_presentation(input)
        result = @submission.submit(input, replace: @replace)
        ["#{MESSAGES.fetch(result.fetch('action'))} #{RESUME_HINT}", result]
      end.run(open_browser:)
    end

    private

    def require_request(condition, message)
      raise OneShotReviewServer::RequestError, message unless condition
    end

    def verify_presentation(input)
      require_request(input.is_a?(Hash) && input['design'] == @identity['design'],
                      'Design Identity does not match this review. Reopen the current review.')
      return unless input['decision'] == 'approve'

      require_request(input['policy_sha256'] == @identity['policy_sha256'],
                      'Policy Snapshot does not match this review. Reopen the current review.')
      require_request(input['basis_sha256'] == @identity['basis_sha256'],
                      'Focus Basis does not match this review. Reopen the current review.')
    end
  end
end
