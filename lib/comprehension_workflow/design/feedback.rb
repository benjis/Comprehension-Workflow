# frozen_string_literal: true

require 'json'
require 'time'
require_relative '../record_fields'

module ComprehensionWorkflow
  module Design
    # Records human feedback for the pending Design Draft so the slice enters revision.
    class Feedback
      include RecordFields

      ALLOWED_KEYS = %w[feedback overall_feedback human_response].freeze

      # @param store [ArtifactStore] slice file store
      # @param workflow [WorkflowStatus] workflow state machine
      # @param checks [RecordChecks] record validator
      # @param recovery [RecoveryChecks] integrity validator
      def initialize(store, workflow, checks, recovery)
        @store = store
        @workflow = workflow
        @checks = checks
        @recovery = recovery
      end

      # @param input [Hash] feedback payload containing feedback/overall_feedback and optional human_response
      # @return [Hash] persisted decision record
      def run(input)
        @store.synchronize do
          @recovery.validate!
          current = @workflow.status
          version = current['version']
          assert(version, 'no design draft exists yet')
          path = "versions/#{version}/decision.json"
          record = build_record(version, input)
          return idempotent_record(path, record) if @store.exist?(path)

          assert(current['action'] == 'decide', 'the design is not pending a decision')
          save_record(path, record)
        end
      end

      private

      def build_record(version, input)
        payload = object(input)
        unknown = payload.keys - ALLOWED_KEYS
        assert(unknown.empty?, "unsupported design feedback fields: #{unknown.join(', ')}")
        comment = extract_feedback(payload)
        response = payload.key?('human_response') ? text(payload, 'human_response') : comment
        record = {
          'design' => @store.design(version), 'decision' => 'feedback',
          'human_response' => response, 'overall_feedback' => comment,
          'recorded_at' => Time.now.utc.iso8601
        }
        supersedes = previous_design_record
        record['supersedes'] = supersedes if supersedes
        record
      end

      def extract_feedback(payload)
        raw = payload['feedback'] || payload['overall_feedback']
        assert(raw.is_a?(String) && raw.valid_encoding? && raw.match?(/[^[:space:]]/),
               'feedback: expected nonempty text')
        raw
      end

      def previous_design_record
        preceding = @store.versions[-2]
        return unless preceding

        %W[design-defect.json decision.json review.json #{preceding}.md draft.md]
          .map { |name| "versions/#{preceding}/#{name}" }
          .find { |path| @store.exist?(path) }
      end

      def idempotent_record(path, record)
        existing = @checks.check(path)
        assert(existing.except('recorded_at') == record.except('recorded_at'), 'the saved decision cannot be changed')
        existing
      end

      def save_record(path, record)
        @checks.check(path, candidate: record, live: true)
        @store.save(path, "#{JSON.pretty_generate(record)}\n")
        @checks.check(path, live: true)
      end
    end
  end
end
