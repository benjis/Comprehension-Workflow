# frozen_string_literal: true

require 'time'

module ComprehensionWorkflow
  # Reports a failed artifact or workflow check.
  class ArtifactError < StandardError; end

  # JSON.parse inserts fields through this hash so duplicate keys cannot replace evidence.
  class UniqueJsonObject < Hash
    def []=(key, value)
      raise ArtifactError, "Duplicate JSON key #{key.inspect}" if key?(key)

      super
    end
  end

  # Shared checks for values read from artifact JSON.
  module RecordFields
    private

    def assert(condition, message)
      raise ArtifactError, message unless condition
    end

    def object(value)
      assert(value.is_a?(Hash), 'expected a JSON object')
      value
    end

    def text(record, key)
      value = record[key]
      assert(value.is_a?(String) && !value.strip.empty?, "#{key}: expected nonempty text")
      value
    end

    def items(record, key)
      value = record[key]
      assert(value.is_a?(Array), "#{key}: expected an array")
      value
    end

    def enum(record, key, values)
      value = record[key]
      assert(values.include?(value), "#{key}: expected one of #{values.join(', ')}")
      value
    end

    def timestamp(record, key)
      value = text(record, key)
      assert(/(?:Z|[+-]\d\d:\d\d)\z/.match?(value), "#{key}: expected an ISO 8601 time with a zone")
      Time.iso8601(value)
    rescue ArgumentError
      raise ArtifactError, "#{key}: expected an ISO 8601 time with a zone"
    end

    def unique_ids(entries, key = 'id')
      ids = entries.map { |entry| text(object(entry), key) }
      assert(ids.uniq == ids, "#{key}: duplicate IDs")
      ids
    end

    def known_ids(record, key, known)
      ids = items(record, key)
      assert(ids.uniq == ids && (ids - known).empty?, "#{key}: duplicate or unknown IDs")
      ids
    end
  end
end
