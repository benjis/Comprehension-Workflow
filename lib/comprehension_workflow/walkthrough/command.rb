# frozen_string_literal: true

require_relative 'error'
require_relative 'session'

module ComprehensionWorkflow
  module Walkthrough
    # Parses `walkthrough <subcommand> [args]` and delegates to Walkthrough::Session.
    class Command
      SUBCOMMANDS = %w[begin capture abort].freeze

      # @param project [String] canonical target project path
      # @param session [Session, nil] optional Session collaborator for testing
      def initialize(project, session: nil)
        @session = session || Session.new(project)
      end

      # Parses and executes a walkthrough subcommand.
      #
      # @param args [Array<String>] subcommand and arguments
      # @return [Hash] JSON-serializable command result
      def run(args)
        subcommand, rest = validate_args!(args)

        if subcommand == 'begin'
          validate_no_extra_args!(rest, 'begin')
          return @session.begin
        end

        if subcommand == 'abort'
          validate_no_extra_args!(rest, 'abort')
          return @session.abort
        end

        options = extract_capture_options!(rest)
        @session.capture(cmd: options[:cmd], timeout: options[:timeout])
      end

      private

      def validate_args!(args)
        if !args.is_a?(Array) || args.empty?
          raise Error.new(
            'invalid_arguments',
            'Use walkthrough begin, walkthrough capture --cmd COMMAND [--timeout SECONDS], or walkthrough abort.'
          )
        end

        subcommand = args.first
        unless SUBCOMMANDS.include?(subcommand)
          raise Error.new('invalid_arguments', "Unknown walkthrough subcommand: #{subcommand}")
        end

        [subcommand, args.drop(1)]
      end

      def validate_no_extra_args!(rest, subcommand)
        return if rest.empty?

        raise Error.new('invalid_arguments', "walkthrough #{subcommand} does not accept additional arguments.")
      end

      def extract_capture_options!(rest)
        options = { cmd: nil, timeout: Session::DEFAULT_TIMEOUT }
        index = 0
        index = consume_capture_token!(rest, index, options) while index < rest.length
        validate_capture_cmd!(options[:cmd])
        options
      end

      def consume_capture_token!(rest, index, options)
        token = rest[index]
        if token == '--cmd'
          options[:cmd] = next_flag_value!(rest, index, '--cmd')
          return index + 2
        end

        if token == '--timeout'
          options[:timeout] = parse_timeout!(next_flag_value!(rest, index, '--timeout'))
          return index + 2
        end

        if token.start_with?('--timeout=')
          options[:timeout] = parse_timeout!(token.delete_prefix('--timeout='))
          return index + 1
        end

        raise Error.new('invalid_arguments', "Unknown or unexpected argument for capture: #{token}")
      end

      def next_flag_value!(rest, index, flag)
        value = rest[index + 1]
        raise Error.new('invalid_arguments', "#{flag} requires a value.") if value.nil?

        value
      end

      def parse_timeout!(raw)
        unless /\A\d+(?:\.\d+)?\z/.match?(raw) && raw.to_f.positive?
          raise Error.new('invalid_arguments', '--timeout must be a positive number of seconds.')
        end

        raw.to_f
      end

      def validate_capture_cmd!(cmd)
        return if cmd.is_a?(String) && !cmd.strip.empty?

        raise Error.new('invalid_arguments', 'walkthrough capture --cmd requires a non-empty command string.')
      end
    end
  end
end
