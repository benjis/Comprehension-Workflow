# frozen_string_literal: true

require_relative 'code_aligned_explanation'
require_relative 'comprehension_feedback'

module ComprehensionWorkflow
  # Resolves the human review of a sealed candidate from saved records.
  class CompletionReviewState
    include RecordFields

    # @param artifacts [Artifacts] target slice
    def initialize(artifacts)
      @artifacts = artifacts
      @store = artifacts.store
      @feedback = ComprehensionFeedback.new(@store)
    end

    # @param implementation [Hash] checked Implementation record
    # @param attempt [String] relative path of the completed attempt
    # @param digest [String, nil] checked walkthrough digest
    # @return [Hash] identity shared by browser submissions and resume
    def self.identity(implementation, attempt, digest)
      { 'design' => implementation.fetch('design'), 'implementation' => attempt,
        'source_sha256' => PolicySnapshot.digest(implementation.fetch('source')), 'explanation_sha256' => digest }
    end

    # @param state [Hash] checked technical Completion state
    # @return [Hash] technical state with the human review next action
    def resume(state)
      state.merge('human_review' => read)
    end

    # @param path [String] saved acknowledgement containing the question
    # @param input [Hash] actual explanation given to the developer
    # @return [Hash] saved answer record and path
    def answer(path, input)
      assert(object(input).keys == ['answer'], 'Expected one answer field')
      @feedback.answer(path, text(input, 'answer')) { checked_identity }
    end

    private

    def read
      identity = checked_identity
      latest = @feedback.latest(identity)
      return { 'status' => 'pending', 'next_action' => 'present', 'review' => identity } unless latest

      action(latest).merge('review' => identity, 'latest' => latest)
    rescue ArtifactError => e
      { 'status' => 'unavailable', 'next_action' => 'none', 'reason' => e.message }
    end

    def action(latest)
      case latest.dig('record', 'response')
      when 'understood'
        { 'status' => 'signed_off', 'next_action' => 'none' }
      when 'potential_issue'
        { 'status' => 'pending_with_feedback', 'next_action' => 'reconsider' }
      when 'explanation_needed'
        answer = @feedback.saved_answer(latest)
        return { 'status' => 'clarification_required', 'next_action' => 'answer' } unless answer

        { 'status' => 'pending', 'next_action' => 'present', 'answer' => answer }
      end
    end

    def checked_identity
      checks = RecordChecks.new(@store)
      completion = checks.check('completion.json')
      attempt, report = completion.values_at('implementation', 'verification')
      implementation = checks.check(attempt)
      ref = implementation.dig('comprehension', 'code_aligned')
      assert(ref, 'The completed attempt has no saved code-aligned walkthrough')
      design = completion.fetch('design')
      focus = FocusExchange.new(@artifacts).read(*design.values_at('version', 'sha256'))
      focus = ImplementationDiscoveries.new(@artifacts).extend_focus(attempt, focus)
      model = CodeAlignedExplanation.new(@store, attempt, implementation, focus, report)
      self.class.identity(implementation, attempt, model.read_artifact(ref).fetch('sha256'))
    end
  end
end
