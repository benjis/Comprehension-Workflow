# frozen_string_literal: true

require_relative 'design_block_index'
require_relative 'focus_context'

module ComprehensionWorkflow
  # Rebuilds the recommendation basis and checks the numbered Focus records.
  class FocusRecords
    include RecordFields

    VERSION = 1
    IDENTITY_FIELDS = %w[design policy_sha256 basis_sha256].freeze
    EXCHANGE_FIELDS = (%w[schema_version overrides] + IDENTITY_FIELDS).freeze
    PATH = %r{\Aversions/([^/]+)/focus-(bases|selections)/[1-9]\d*\.json\z}

    # @param store [ArtifactStore] slice containing the draft, review, and records
    def initialize(store)
      @store = store
      @snapshot = PolicySnapshot.new(store)
    end

    # @param path [String] slice-relative Basis or Selection path
    # @param candidate [Hash, nil] record about to be written
    # @return [Hash] checked Focus record
    def check(path, candidate = nil)
      version, kind = PATH.match(path).captures
      record = object(candidate || read(path))
      assert(record['design'] == @store.design(version), 'Focus record Design Identity does not match the draft')
      kind == 'bases' ? basis(record) : selection(record, "versions/#{version}")
      record
    end

    # @param design [Hash] exact Design Identity
    # @param input [Hash] B3 assessments
    # @return [FocusContext] recommendations rebuilt from the saved draft and B5 snapshot
    def context(design, input)
      actual, markdown = @store.read_design(design.fetch('version'))
      assert(actual == design, 'Focus Basis Design Identity does not match the draft')
      base = File.dirname(design.fetch('path'))
      review = @store.record("#{base}/review.json", object_class: UniqueJsonObject)
      assert(review['design'] == design, 'Focus Basis review does not match the draft')
      snapshot = @snapshot.for_review(review, base)
      assert(snapshot, 'Focus Basis requires a frozen Policy Snapshot')
      policy = snapshot.slice('policy', 'policy_sha256').merge('policy_source' => 'snapshot')
      FocusContext.from_snapshot(DesignBlockIndex.build(design, markdown), policy, input)
    end

    # @param record [Hash] prepared Basis record
    # @return [FocusContext] independently checked context
    def basis(record)
      check_record(record, IDENTITY_FIELDS + %w[schema_version assessments])
      result = context(record.fetch('design'), record.fetch('assessments'))
      assert(result.to_h.slice(*IDENTITY_FIELDS) == record.slice(*IDENTITY_FIELDS),
             'Focus Basis identities do not match the reconstructed context')
      result
    end

    # @param record [Hash] persisted Selection
    # @param base [String] version directory relative to the slice
    # @return [Hash] independently resolved effective Focus
    def selection(record, base)
      check_record(record, EXCHANGE_FIELDS + %w[basis selection_sha256])
      path = text(record, 'basis')
      assert(%r{\A#{Regexp.escape(base)}/focus-bases/[1-9]\d*\.json\z}.match?(path),
             'Focus Selection must reference a Basis in the same design version')
      payload = record.slice(*EXCHANGE_FIELDS)
      result = basis(read(path)).resolve(payload.except('schema_version'))
      assert(result.fetch('overrides') == record.fetch('overrides'), 'Focus Selection overrides are not canonical')
      assert(record['selection_sha256'] == PolicySnapshot.digest(payload), 'Focus Selection digest does not match')
      result
    end

    # @param input [Hash] browser exchange
    # @return [Hash] the exchange fields checked before resolving identities and targets
    def exchange(input)
      check_fields(input, EXCHANGE_FIELDS)
      input
    end

    # @param path [String] slice-relative record path
    # @return [Hash] strictly parsed Focus record
    def read(path) = @store.record(path, object_class: UniqueJsonObject)

    private

    def check_record(record, fields)
      check_fields(record, fields + ['recorded_at'])
      timestamp(record, 'recorded_at')
    end

    def check_fields(record, fields)
      object(record)
      assert(record.keys.size == fields.size && (fields - record.keys).empty?,
             "Expected Focus fields #{fields.join(', ')}")
      assert(record['schema_version'].eql?(VERSION), 'Unsupported Focus schema_version')
    end
  end
end
