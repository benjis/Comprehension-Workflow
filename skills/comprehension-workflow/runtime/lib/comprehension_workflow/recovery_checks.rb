# frozen_string_literal: true

module ComprehensionWorkflow
  # Protects retained references and sequence identities during recovery.
  class RecoveryChecks
    INDEX = '.sequence-index.json'
    ATTEMPT_JOURNAL = %r{
      \Aversions/(v[^/]+)/implementation/[1-9]\d*/
      (?:comprehension-captures|implementation-discoveries)/[1-9]\d*\.json\z
    }x

    # @param store [ArtifactStore] slice file store
    # @param checks [RecordChecks] artifact reference validator
    def initialize(store, checks)
      @store = store
      @checks = checks
    end

    # @return [void]
    def validate!
      paths = @store.persisted_paths
      require_slice_metadata(paths)
      validate_sequences(paths)
      @store.versions.each { |version| @store.design(version) }
      paths.select { |path| record_path?(path) }.each { |path| @checks.check(path) }
      paths.grep(/\.log\.run\.json\z/).each { |path| validate_capture(path) }
    rescue ArtifactError => e
      raise ArtifactError, "Integrity error: #{e.message}"
    end

    # @param path [String] numbered JSON artifact already saved under the slice lock
    # @return [void]
    def remember(path)
      return unless numbered_path?(path)

      directory = File.dirname(path)
      number = File.basename(path, '.json').to_i
      index = sequence_index
      return if index.fetch(directory, 0) >= number

      # Publish the artifact first. A retry can reconstruct the index from a published file.
      index[directory] = number
      @store.save(INDEX, "#{JSON.pretty_generate(index)}\n", replace: true)
    end

    private

    def require_slice_metadata(paths)
      return if paths.empty? || @store.exist?('slice.json')

      raise ArtifactError, 'slice.json is missing from a slice with history; restore the original file'
    end

    def validate_sequences(paths)
      index = sequence_index
      groups = paths.select { |path| numbered_path?(path) }.group_by { |path| File.dirname(path) }
      (index.keys | groups.keys).each do |directory|
        actual = @store.numbered(directory)
        actual.each_with_index do |path, index_in_directory|
          require_number(directory, index_in_directory + 1, path)
        end
        require_number(directory, actual.size + 1, nil) if actual.size < index.fetch(directory, 0)
      end
    end

    def require_number(directory, number, path)
      expected = "#{directory}/#{number}.json"
      return if path == expected

      raise ArtifactError, "#{expected} is missing from the sequence; restore the original record"
    end

    def sequence_index
      return {} unless @store.exist?(INDEX)

      index = @store.record(INDEX)
      index.each do |directory, number|
        unless numbered_path?("#{directory}/1.json") && number.is_a?(Integer) && number.positive?
          raise ArtifactError, "#{INDEX}: invalid sequence entry"
        end
      end
      index
    end

    def record_path?(path)
      path == 'slice.json' || RecordChecks::VERSION_RECORD.match?(path) || RecordChecks::BLOCK_RECORD.match?(path)
    end

    def validate_capture(metadata)
      log = metadata.delete_suffix('.run.json')
      return unless CommandCapture::OUTPUT_PATH.match?(log)

      record = @store.record(metadata)
      raise ArtifactError, "#{metadata} refers to a different log" unless record['output'] == log
      raise ArtifactError, "#{log} is missing; restore the original capture" unless File.file?(@store.path(log))

      @store.record(record['implementation']) if record.key?('implementation')
    end

    def numbered_path?(path)
      match = RecordChecks::VERSION_RECORD.match(path)
      journal = ATTEMPT_JOURNAL.match(path)
      return ArtifactStore::VERSION.match?(journal[1]) if journal

      RecordChecks::BLOCK_RECORD.match?(path) || (match && match[4] && ArtifactStore::VERSION.match?(match[1]))
    end
  end
end
