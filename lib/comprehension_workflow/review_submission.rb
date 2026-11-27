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
      'reject' => ['reason']
    }.freeze

    # @param artifacts [Artifacts] target project and slice
    def initialize(artifacts)
      @artifacts = artifacts
      @store = artifacts.store
      @checks = RecordChecks.new(@store)
    end

    # @param input [Hash] human's submitted review
    # @param replace [String, nil] expected current Focus Selection digest for explicit replacement
    # @return [Hash] recorded decision or clarification action
    def submit(input, replace: nil)
      decision = validate(input)
      @store.synchronize do
        design = checked_design(input)
        if decision == 'clarify'
          clarify(design, input.fetch('question'))
        else
          decide(design, decision, input, replace)
        end
      end
    end

    private

    def validate(input)
      object(input)
      assert(input['schema_version'].eql?(1), 'Unsupported review submission schema_version')
      decision = enum(input, 'decision', FIELDS.keys)
      required = COMMON + FIELDS.fetch(decision)
      assert(input.keys.size == required.size && (required - input.keys).empty?,
             "Expected review submission fields: #{required.join(', ')}")
      text(input, 'question') if decision == 'clarify'
      text(input, 'reason') if decision == 'reject'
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

    def decide(design, decision, input, replace)
      version, sha = design.values_at('version', 'sha256')
      response = { 'human_response' => PolicySnapshot.canonical_json(input) }
      if decision == 'approve'
        response['policy_sha256'] = input['policy_sha256']
        record = @artifacts.decision(version, sha, 'approve', response) do
          FocusExchange.new(@artifacts).import(input.except('decision'), replace: replace)
        end
      else
        review = @checks.check("versions/#{version}/review.json")
        response['policy_sha256'] = review.dig('policy_snapshot', 'sha256') if review.key?('policy_snapshot')
        response['reason'] = input.fetch('reason')
        record = @artifacts.decision(version, sha, 'reject', response)
      end
      { 'action' => decision == 'approve' ? 'approved' : 'rejected', 'record' => record }
    end

    def clarify(design, question)
      version = design.fetch('version')
      assert(@artifacts.status.values_at('phase', 'action', 'version') == ['design_review', 'decide', version],
             'The design is not pending a decision')
      directory = "versions/#{version}/clarifications"
      fields = { 'design' => design, 'question' => question }
      paths = @store.numbered(directory)
      path = paths.find { |relative| @checks.check(relative).except('recorded_at') == fields }
      path ||= "#{directory}/#{paths.length + 1}.json"
      record = @store.exist?(path) ? @checks.check(path) : fields.merge('recorded_at' => now)
      record = @artifacts.write(path, record)
      { 'action' => 'clarification_required', 'path' => path, 'record' => record }
    end

    def now = Time.now.utc.iso8601
  end
end
