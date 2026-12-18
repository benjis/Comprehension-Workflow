# frozen_string_literal: true

require_relative 'error'
require_relative 'session'

module ComprehensionWorkflow
  module Walkthrough
    # Parses `walkthrough <subcommand> [args]` and delegates to Walkthrough::Session.
    class Command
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
          validate_begin_args!(rest)
          return @session.begin
        end

        cmd = extract_capture_cmd!(rest)
        @session.capture(cmd: cmd)
      end

      private

      def validate_args!(args)
        if !args.is_a?(Array) || args.empty?
          raise Error.new('invalid_arguments', 'Use walkthrough begin or walkthrough capture --cmd COMMAND.')
        end

        subcommand = args.first
        if subcommand != 'begin' && subcommand != 'capture'
          raise Error.new('invalid_arguments', "Unknown walkthrough subcommand: #{subcommand}")
        end

        [subcommand, args.drop(1)]
      end

      def validate_begin_args!(rest)
        raise Error.new('invalid_arguments', 'walkthrough begin does not accept additional arguments.') if rest.any?
      end

      def extract_capture_cmd!(rest)
        if rest.length != 2 || rest[0] != '--cmd'
          raise Error.new('invalid_arguments', 'Use walkthrough capture --cmd COMMAND.')
        end

        cmd = rest[1]
        if !cmd.is_a?(String) || cmd.strip.empty?
          raise Error.new('invalid_arguments', 'walkthrough capture --cmd requires a non-empty command string.')
        end

        cmd
      end
    end
  end
end
