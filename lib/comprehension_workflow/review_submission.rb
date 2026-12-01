# frozen_string_literal: true

require_relative 'artifacts'
require_relative 'focus_exchange'

module ComprehensionWorkflow
  # Checks and applies a browser review using the existing Workflow transitions.
  class ReviewSubmission
    include RecordFields

    COMMON = %w[schema_version design decision].freeze
    FIELDS = {
      'approve' => %w[policy_sha256 basis_sha256 overrides],
      'clarify' => ['question'],
      'feedback' => [],
      'reject' => ['reason']
    }.freeze
    ACTIONS = { 'approve' => 'approved', 'feedback' => 'feedback_submitted', 'reject' => 'rejected' }.freeze
    OPTIONAL = {
      'feedback' => %w[annotations overall_feedback],
      'reject' => %w[annotations]
    }.freeze

    # @param artifacts [Artifacts] target project and slice
    def initialize(artifacts)
      @artifacts = artifacts
      @store = artifacts.store
      @checks = RecordChecks.new(@store)
    end

    # @param input [Hash] human's submitted review
    # @param replace [String, nil] expected current Focus Selection digest for explicit replacement
    # @return [Hash] recorded decision and next action
    def submit(input, replace: nil)
      decision = validate(input)
      @store.synchronize do
        design = checked_design(input)
        # Older clients can still send a question. It now requests a draft revision.
        if decision == 'clarify'
          input = input.merge('decision' => 'feedback',
                              'overall_feedback' => input.fetch('question')).except('question')
        end
        decide(design, input, replace)
      end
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
      text(input, 'question') if decision == 'clarify'
      decision
    end

    def checked_design(input)
      submitted = object(input['design'])
      version = text(submitted, 'version')
      assert(ArtifactStore::VERSION.match?(version), 'Invalid design version')
      actual = @store.design(version)
      assert(actual == submitted, 'Review submission Design Identity does not match')
      actual
    end

    def decide(design, input, replace)
      version, sha = design.values_at('version', 'sha256')
      decision = input.fetch('decision')
      response = input.slice('reason', 'annotations', 'overall_feedback')
      response['human_response'] = PolicySnapshot.canonical_json(input)
      if decision == 'approve'
        response['policy_sha256'] = input['policy_sha256']
        record = @artifacts.decision(version, sha, decision, response) do
          FocusExchange.new(@artifacts).import(input.except('decision'), replace: replace)
        end
      else
        review = @checks.check("versions/#{version}/review.json")
        response['policy_sha256'] = review.dig('policy_snapshot', 'sha256') if review.key?('policy_snapshot')
        record = @artifacts.decision(version, sha, decision, response)
      end
      { 'action' => ACTIONS.fetch(decision), 'record' => record }
    end
  end
end
