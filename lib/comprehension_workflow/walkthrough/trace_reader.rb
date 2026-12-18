# frozen_string_literal: true

require 'json'
require_relative 'error'

module ComprehensionWorkflow
  module Walkthrough
    # Reads 4-field JSONL Runtime Trace records, skipping malformed lines and enforcing caps.
    class TraceReader
      REQUIRED_KEYS = %w[file line label data].freeze
      MAX_TOTAL_EVENTS = 50
      MAX_EVENTS_PER_SITE = 5
      MAX_PAYLOAD_CHARS = 2000

      REASON_PER_SITE = 'per_site_limit_exceeded (max 5 per file:line)'
      REASON_TOTAL_EVENTS = 'total_events_limit_exceeded (max 50 events)'
      REASON_PAYLOAD = 'payload_truncated (max 2000 chars)'
      REASON_ORDER = [REASON_PER_SITE, REASON_TOTAL_EVENTS, REASON_PAYLOAD].freeze

      # Reads JSONL Runtime Trace events from the given path with truncation and tolerance rules.
      #
      # @param path [String] temporary JSONL trace file path
      # @return [Hash] parsed events, truncation flags, and skipped line count
      def read(path)
        validate_path!(path)
        return empty_result unless File.file?(path)

        process_lines(File.readlines(path, chomp: true))
      end

      private

      def validate_path!(path)
        return if path.is_a?(String) && !path.strip.empty?

        raise Error.new('invalid_arguments', 'Trace path must be a non-empty string.')
      end

      def process_lines(lines)
        state = { events: [], site_counts: Hash.new(0), reasons: [], skipped_lines: 0 }
        lines.each do |line|
          next if line.strip.empty?

          event = parse_valid_event(line)
          if event.nil?
            state[:skipped_lines] += 1
          else
            record_event(event, state)
          end
        end
        build_result(state[:events], state[:reasons], state[:skipped_lines])
      end

      def record_event(event, state)
        site_key = "#{event['file']}:#{event['line']}"
        if state[:site_counts][site_key] >= MAX_EVENTS_PER_SITE
          add_reason(state[:reasons], REASON_PER_SITE)
          return
        end

        if state[:events].length >= MAX_TOTAL_EVENTS
          add_reason(state[:reasons], REASON_TOTAL_EVENTS)
          return
        end

        state[:site_counts][site_key] += 1
        event['data'] = truncate_payload(event['data'], state[:reasons])
        state[:events] << event
      end

      def parse_valid_event(line)
        parsed = JSON.parse(line)
        return nil unless parsed.is_a?(Hash) && REQUIRED_KEYS.all? { |key| parsed.key?(key) }

        {
          'file' => parsed['file'],
          'line' => parsed['line'],
          'label' => parsed['label'],
          'data' => parsed['data']
        }
      rescue JSON::ParserError
        nil
      end

      def truncate_payload(data, reasons)
        serialized = JSON.generate(data)
        return data if serialized.length <= MAX_PAYLOAD_CHARS

        add_reason(reasons, REASON_PAYLOAD)
        "#{serialized[0, MAX_PAYLOAD_CHARS]}... [truncated, total #{serialized.length} chars]"
      end

      def add_reason(reasons, reason)
        reasons << reason unless reasons.include?(reason)
      end

      def empty_result
        build_result([], [], 0)
      end

      def build_result(events, reasons, skipped_lines)
        ordered_reasons = REASON_ORDER.select { |reason| reasons.include?(reason) }
        {
          'events' => events,
          'truncated' => ordered_reasons.any?,
          'truncation_reason' => ordered_reasons.empty? ? nil : ordered_reasons.join('; '),
          'skipped_lines' => skipped_lines
        }
      end
    end
  end
end
