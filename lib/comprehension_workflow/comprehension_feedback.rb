# frozen_string_literal: true

require_relative 'record_fields'

module ComprehensionWorkflow
  # Records self-reported feedback separately from functional Completion.
  class ComprehensionFeedback
    include RecordFields

    DIRECTORY = 'comprehension-acknowledgements'
    OPTIONS = {
      'understood' => 'I understand this implementation',
      'explanation_needed' => 'I need further explanation',
      'potential_issue' => 'I found a potential issue'
    }.freeze

    # @param store [ArtifactStore] completed slice
    def initialize(store)
      @store = store
    end

    # @param identity [Hash] exact completed attempt and presented explanation
    # @return [Hash, nil] last feedback matching this version of the review
    def latest(identity)
      records(@store.numbered(DIRECTORY)).reverse.find { |entry| entry.dig('record', 'review') == identity }
    end

    # @param input [Hash] data from the review page
    # @yieldreturn [Hash] freshly checked review identity
    # @return [Hash] action and persisted record
    def submit(input)
      response = validate(input)
      saved = @store.record_comprehension_feedback do |paths|
        assert(input['review'] == yield, 'This review no longer matches the final attempt or explanation. Reopen it.')
        prior = records(paths).reverse.find { |entry| entry.dig('record', 'review') == input['review'] }
        next prior if prior&.fetch('record')&.except('recorded_at') == input

        input.merge('recorded_at' => Time.now.utc.iso8601)
      end
      saved.merge('action' => response)
    end

    private

    def validate(input)
      object(input)
      assert(input['schema_version'].eql?(1), 'Unsupported comprehension feedback schema')
      response = enum(input, 'response', OPTIONS.keys)
      fields = %w[schema_version review response]
      fields << 'text' unless response == 'understood'
      assert(input.keys.sort == fields.sort, 'Unexpected comprehension feedback fields')
      text(input, 'text') if fields.include?('text')
      response
    end

    def records(paths)
      paths.each_with_index.map do |path, index|
        assert(path == "#{DIRECTORY}/#{index + 1}.json", 'A comprehension feedback record is missing')
        record = @store.record(path, object_class: UniqueJsonObject)
        assert(record['schema_version'].eql?(1), 'Unsupported saved comprehension feedback schema')
        enum(record, 'response', OPTIONS.keys)
        timestamp(record, 'recorded_at')
        { 'path' => path, 'record' => record }
      end
    end
  end
end
