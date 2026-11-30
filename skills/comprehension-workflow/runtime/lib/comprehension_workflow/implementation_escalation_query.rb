# frozen_string_literal: true

require_relative 'implementation_escalation'

module ComprehensionWorkflow
  # Binds an escalation query to the current approved implementation attempt.
  class ImplementationEscalationQuery
    extend RecordFields

    # @param artifacts [Artifacts] read access to the target project and current slice
    # @param input [Hash] claimed design, attempt path, and implementation findings
    # @return [Hash] checked identity, findings, and suggested next action
    # @raise [ArtifactError] if the input or its workflow references cannot be used
    def self.read(artifacts, input)
      evaluate(artifacts, context(artifacts, input), input.fetch('candidates'))
    end

    # @param artifacts [Artifacts] slice containing the current attempt
    # @param input [Hash] escalation input
    # @return [Hash] checked attempt and Approved Design context
    def self.context(artifacts, input)
      assert(input.is_a?(Hash), 'implementation escalation input must be an object')
      required = %w[design implementation candidates]
      missing = required - input.keys
      unknown = input.keys - required
      assert(missing.empty? && unknown.empty?, "input keys: missing #{missing.inspect}, unknown #{unknown.inspect}")

      checked_context(artifacts.status, artifacts.store, input)
    end

    # @param artifacts [Artifacts] slice containing the Approved Design
    # @param context [Hash] checked attempt and Approved Design context
    # @param candidates [Array<Hash>] submitted findings
    # @return [Hash] Policy outcomes for the findings
    def self.evaluate(artifacts, context, candidates)
      design = context.fetch(:design)
      policy = artifacts.policy_for_design(design.fetch('version'), design.fetch('sha256')).fetch('policy')
      ImplementationEscalation.build(context, policy, candidates)
    end

    def self.checked_context(state, store, input)
      attempt = input['implementation']
      assert(state.values_at('phase', 'action') == %w[implementation resume_attempt] &&
             state['implementation'] == attempt,
             'implementation must reference the current in-progress attempt')

      record = store.record(attempt)
      approval = store.record(record.fetch('approval'))
      identity, markdown = store.read_design(state.fetch('version'))
      assert(record['status'] == 'in_progress', 'implementation attempt is no longer in progress')
      assert(approval['decision'] == 'approve' &&
             [input['design'], record['design'], approval['design']].all? { |entry| entry == identity },
             'design identity must match the current attempt, approval, and saved draft')
      { store: store, design: identity, markdown: markdown, implementation: attempt }
    end
    private_class_method :checked_context
  end
end
