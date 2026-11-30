# frozen_string_literal: true

require_relative 'record_fields'

module ComprehensionWorkflow
  # Records self-reported feedback separately from functional Completion.
  class ComprehensionFeedback
    include RecordFields

    DIRECTORY = 'comprehension-acknowledgements'
    ANSWERS = 'comprehension-answers'
    RESPONSE_PATH = %r{\A#{DIRECTORY}/([1-9]\d*)\.json\z}
    OPTIONS = {
      'understood' => 'I understand this implementation / Sign off',
      'explanation_needed' => 'Clarification required',
      'potential_issue' => 'Not ready to sign off'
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
        next prior if repeated?(prior, input)

        input.merge('recorded_at' => Time.now.utc.iso8601)
      end
      saved.merge('action' => response)
    end

    # @param path [String] latest feedback path for this review
    # @param answer [String] explanation given to the human
    # @yieldreturn [Hash] freshly checked exact review identity
    # @return [Hash] checked saved answer
    def answer(path, answer)
      relative = answer_path(path)
      @store.record_comprehension_answer(relative) do
        feedback = latest(yield)
        assert(feedback && feedback['path'] == path && feedback.dig('record', 'response') == 'explanation_needed',
               'Answer must reference the latest clarification for this completed review')
        prior = saved_answer(feedback)
        next prior.fetch('record') if prior && prior.dig('record', 'answer') == answer

        assert(!prior, 'This clarification already has a saved answer')
        { 'schema_version' => 1, 'review' => feedback.dig('record', 'review'), 'feedback' => path,
          'answer' => answer, 'recorded_at' => Time.now.utc.iso8601 }
      end
    end

    # @param feedback [Hash] checked clarification record and path
    # @return [Hash, nil] matching answer, if one was saved
    def saved_answer(feedback)
      path = answer_path(feedback.fetch('path'))
      return unless @store.exist?(path)

      record = @store.record(path, object_class: UniqueJsonObject)
      assert(record['schema_version'].eql?(1) && record['feedback'] == feedback['path'] &&
             record['review'] == feedback.dig('record', 'review'), 'Saved answer does not match its clarification')
      text(record, 'answer')
      timestamp(record, 'recorded_at')
      { 'path' => path, 'record' => record }
    end

    private

    def repeated?(prior, input)
      return false unless prior&.fetch('record')&.except('recorded_at') == input

      input['response'] != 'explanation_needed' || !saved_answer(prior)
    end

    def answer_path(path)
      match = RESPONSE_PATH.match(path)
      assert(match, 'Expected a comprehension acknowledgement path')
      "#{ANSWERS}/#{match[1]}.json"
    end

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
