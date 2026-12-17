# frozen_string_literal: true

require 'json'
require 'time'
require_relative '../record_fields'

module ComprehensionWorkflow
  module Design
    # Shared persistence and idempotency logic for Design Review decisions (approve / feedback).
    module Decision
      include RecordFields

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

      private

      def persist_decision
        @store.synchronize do
          @recovery.validate!
          current = @workflow.status
          version = current['version']
          assert(version, 'no design draft exists yet')
          path = "versions/#{version}/decision.json"
          record = yield(version)
          supersedes = previous_design_record
          record['supersedes'] = supersedes if supersedes
          return idempotent_record(path, record) if @store.exist?(path)

          assert(current['action'] == 'decide', 'the design is not pending a decision')
          save_record(path, record)
        end
      end

      def previous_design_record
        preceding = @store.versions[-2]
        return unless preceding

        %W[design-defect.json decision.json #{preceding}.md]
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

    # Re-reads the current draft from disk, recomputes SHA-256, and locks it as Approved Design.
    class Approve
      include Decision

      ALLOWED_KEYS = %w[human_response].freeze

      # @param input [Hash] optional approval payload containing human_response
      # @return [Hash] persisted approval decision record
      def run(input = {})
        persist_decision { |version| build_record(version, input) }
      end

      private

      def build_record(version, input)
        payload = object(input || {})
        unknown = payload.keys - ALLOWED_KEYS
        assert(unknown.empty?, "unsupported approval fields: #{unknown.join(', ')}")
        response = payload.key?('human_response') ? text(payload, 'human_response') : 'Approved'
        {
          'design' => @store.design(version), 'decision' => 'approve',
          'human_response' => response, 'recorded_at' => Time.now.utc.iso8601
        }
      end
    end

    # Records human feedback for the pending Design Draft so the slice enters revision.
    class Feedback
      include Decision

      ALLOWED_KEYS = %w[feedback human_response].freeze

      # @param input [Hash] feedback payload containing feedback and optional human_response
      # @return [Hash] persisted decision record
      def run(input)
        persist_decision { |version| build_record(version, input) }
      end

      private

      def build_record(version, input)
        payload = object(input)
        unknown = payload.keys - ALLOWED_KEYS
        assert(unknown.empty?, "unsupported design feedback fields: #{unknown.join(', ')}")
        comment = text(payload, 'feedback')
        response = payload.key?('human_response') ? text(payload, 'human_response') : comment
        {
          'design' => @store.design(version), 'decision' => 'feedback',
          'human_response' => response, 'overall_feedback' => comment,
          'recorded_at' => Time.now.utc.iso8601
        }
      end
    end
  end
end
