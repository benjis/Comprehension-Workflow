# frozen_string_literal: true

require_relative '../../artifacts'

module ComprehensionWorkflow
  # Checks and applies a browser review using the existing Workflow transitions.
  class ReviewSubmission
    include RecordFields

    COMMON = %w[schema_version design decision].freeze
    FIELDS = {
      'approve' => [],
      'feedback' => [],
      'reject' => ['reason']
    }.freeze
    OUTCOMES = {
      'approve' => ['approved', 'Approve Design'],
      'feedback' => ['feedback_submitted', 'Submit Feedback'],
      'reject' => ['rejected', 'Reject with Reason']
    }.freeze
    OPTIONAL = {
      'feedback' => %w[annotations overall_feedback],
      'reject' => %w[annotations]
    }.freeze

    # @param artifacts [Artifacts] target project and slice
    def initialize(artifacts)
      @artifacts = artifacts
      @store = artifacts.store
    end

    # @param input [Hash] human's submitted review
    # @return [Hash] recorded decision and next action
    def submit(input)
      validate(input)
      @store.synchronize { decide(checked_design(input), input) }
    end

    private

    def validate(input)
      object(input)
      assert(input['schema_version'].eql?(1), 'Unsupported review submission schema_version')
      decision = enum(input, 'decision', FIELDS.keys)
      required = COMMON + FIELDS.fetch(decision)
      allowed = required + OPTIONAL.fetch(decision, [])
      assert((required - input.keys).empty? && (input.keys - allowed).empty?,
             "Expected review submission fields: #{allowed.join(', ')}")
    end

    def checked_design(input)
      submitted = object(input['design'])
      version = text(submitted, 'version')
      assert(ArtifactStore::VERSION.match?(version), 'Invalid design version')
      actual = @store.design(version)
      assert(actual == submitted, 'Review submission Design Identity does not match')
      actual
    end

    def decide(design, input)
      version, sha = design.values_at('version', 'sha256')
      decision = input.fetch('decision')
      action, label = OUTCOMES.fetch(decision)
      response = input.slice('reason', 'annotations', 'overall_feedback')
      response['human_response'] = label
      record = @artifacts.decision(version, sha, decision, response)
      { 'action' => action, 'record' => record }
    end
  end
end
