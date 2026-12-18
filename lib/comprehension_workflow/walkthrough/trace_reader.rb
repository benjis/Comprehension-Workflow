# frozen_string_literal: true

require 'json'
require_relative 'error'

module ComprehensionWorkflow
  module Walkthrough
    # Reads and validates 4-field JSONL Runtime Trace records from disk.
    class TraceReader
      REQUIRED_KEYS = %w[file line label data].freeze

      # Reads JSONL Runtime Trace events from the given path.
      #
      # @param path [String] temporary JSONL trace file path
      # @return [Hash] parsed events and capture metadata
      def read(path)
        validate_path!(path)
        return empty_result unless File.file?(path)

        events = parse_lines(File.readlines(path, chomp: true))
        build_result(events)
      end

      private

      def validate_path!(path)
        return if path.is_a?(String) && !path.strip.empty?

        raise Error.new('invalid_arguments', 'Trace path must be a non-empty string.')
      end

      def parse_lines(lines)
        events = []
        lines.each do |line|
          events << parse_event(line) unless line.strip.empty?
        end
        events
      end

      def parse_event(line)
        parsed = parse_json_line(line)
        validate_event_shape!(parsed)
        {
          'file' => parsed['file'],
          'line' => parsed['line'],
          'label' => parsed['label'],
          'data' => parsed['data']
        }
      end

      def parse_json_line(line)
        JSON.parse(line)
      rescue JSON::ParserError => e
        raise Error.new('invalid_trace', "Malformed JSONL trace line: #{e.message}")
      end

      def validate_event_shape!(parsed)
        raise Error.new('invalid_trace', 'JSONL trace line must be a JSON object.') unless parsed.is_a?(Hash)

        missing_keys = REQUIRED_KEYS.reject { |key| parsed.key?(key) }
        return if missing_keys.empty?

        raise Error.new('invalid_trace', "JSONL trace event missing required keys: #{missing_keys.join(', ')}")
      end

      def empty_result
        build_result([])
      end

      def build_result(events)
        {
          'events' => events,
          'truncated' => false,
          'truncation_reason' => nil,
          'skipped_lines' => 0
        }
      end
    end
  end
end
