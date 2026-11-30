# frozen_string_literal: true

require 'digest'
require 'json'
require_relative 'policy'
require_relative 'record_fields'
require_relative 'unique_json_object'

module ComprehensionWorkflow
  # Stores the effective Policy for a reviewed design and checks its historical references.
  class PolicySnapshot
    include RecordFields
    extend RecordFields

    FILENAME = 'policy-snapshot.json'
    FORMAT = 1

    # @param store [ArtifactStore] access to the slice records and project configuration
    def initialize(store)
      @store = store
    end

    # @param record [Hash] effective Policy or another record using the same canonical format
    # @return [String] SHA-256 of the canonical UTF-8 JSON record
    def self.digest(record)
      Digest::SHA256.hexdigest(canonical_json(record))
    end

    # @param record [Hash] JSON record
    # @return [String] compact JSON with sorted object keys
    def self.canonical_json(record) = JSON.generate(canonical(record))

    # @param design [Hash] exact saved design being reviewed
    # @return [Hash] reference to the frozen Policy
    # @note The caller holds the slice write lock.
    def prepare(design)
      path = "#{File.dirname(design.fetch('path'))}/#{FILENAME}"
      unless @store.exist?(path)
        policy = load_project_policy
        record = { 'schema_version' => FORMAT, 'design' => design, 'policy_sha256' => self.class.digest(policy),
                   'policy' => policy }
        @store.save(path, "#{JSON.pretty_generate(record)}\n")
      end
      saved = read(path, design)
      { 'path' => path, 'sha256' => saved.fetch('policy_sha256') }
    end

    # @param path [String] snapshot path relative to the slice
    # @param design [Hash] identity of the saved draft
    # @return [Hash] checked snapshot record
    def read(path, design)
      record = @store.record(path, object_class: UniqueJsonObject)
      validate(record, design, path)
      record
    rescue ArtifactError => e
      raise ArtifactError, "#{path}: #{e.message}"
    end

    # @param record [Hash] parsed snapshot to validate
    # @param design [Hash] exact saved draft identity
    # @param path [String] snapshot location for diagnostics
    # @return [void]
    def validate(record, design, path)
      assert(record.keys.sort == %w[design policy policy_sha256 schema_version], 'invalid snapshot fields')
      assert(record['schema_version'].eql?(FORMAT), 'unsupported schema_version')
      assert(record['design'] == design, 'snapshot design does not match the saved draft')
      policy = Policy.validate_effective(record['policy'], path)
      assert(record['policy_sha256'] == self.class.digest(policy), 'policy_sha256 does not match saved Policy')
    rescue PolicyError, JSON::GeneratorError, EncodingError, ArgumentError => e
      raise ArtifactError, e.message
    end

    # @param review [Hash] review whose snapshot link is being checked
    # @param base [String] version directory relative to the slice
    # @return [Hash, nil] checked snapshot, or nil for a legacy review
    def for_review(review, base)
      path = "#{base}/#{FILENAME}"
      unless review.key?('policy_snapshot')
        assert(!@store.exist?(path), "missing policy_snapshot reference to #{path}; restore the original review")
        return nil
      end

      reference = object(review['policy_snapshot'])
      assert(reference.keys.sort == %w[path sha256] && reference['path'] == path,
             "policy_snapshot must reference #{path}")
      snapshot = read(path, review.fetch('design'))
      assert(reference['sha256'] == snapshot['policy_sha256'], "policy_snapshot SHA-256 does not match #{path}")
      snapshot
    end

    # @param review [Hash] checked review record
    # @param decision [Hash] human response or saved decision with its Policy digest
    # @return [void]
    def self.check_decision(review, decision)
      reference = review['policy_snapshot']
      if reference
        assert(decision['policy_sha256'] == reference.fetch('sha256'),
               'policy_sha256 must match the presented review snapshot')
      else
        assert(!decision.key?('policy_sha256'), 'policy_sha256 requires an associated review policy_snapshot')
      end
    end

    # @param store [ArtifactStore] target slice
    # @param checks [RecordChecks] artifact validator
    # @param recovery [RecoveryChecks] historical integrity validator
    # @param version [String] reviewed design version
    # @param expected_sha256 [String] exact draft SHA-256
    # @return [Hash] design, effective Policy and its historical provenance
    def self.for_design(store, checks, recovery, version, expected_sha256)
      recovery.validate!
      design = store.design(version)
      assert(design['sha256'] == expected_sha256, "#{design['path']}: expected SHA-256 does not match")
      base = "versions/#{version}"
      review_path = "#{base}/review.json"
      assert(store.exist?(review_path), "#{review_path}: prepare the review before querying its Policy")
      review = checks.check(review_path)
      result = new(store).for_review(review, base)
      return reply(design, 'snapshot', result['policy_sha256'], result['policy']) if result

      reply(design, 'legacy_live', nil, new(store).load_project_policy)
    end

    # @return [Hash] current effective Policy, used to freeze it or inspect a legacy review
    def load_project_policy
      Policy.load_for_project(@store.project)
    rescue PolicyError => e
      raise ArtifactError, e.message
    end

    def self.reply(design, source, digest, policy)
      { 'design' => design, 'policy_source' => source, 'policy_sha256' => digest, 'policy' => policy }
    end

    def self.canonical(value)
      case value
      when Hash then value.keys.sort.to_h { |key| [key, canonical(value.fetch(key))] }
      when Array then value.map { |entry| canonical(entry) }
      else value
      end
    end

    private_class_method :reply, :canonical
  end
end
