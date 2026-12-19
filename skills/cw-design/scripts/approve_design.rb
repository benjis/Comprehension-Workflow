#!/usr/bin/env ruby
# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'json'
require 'optparse'
require 'tempfile'
require 'time'
require_relative 'validate_draft'

module CwDesign
  # Error raised when a gate check or state-lock invariant fails.
  class GateError < StandardError; end

  # Re-validates a draft, computes SHA-256 on raw disk bytes, and atomically locks .cw/state.json.
  class DesignApprover
    SLICE_ID_PATTERN = /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/
    SCHEMA_VERSION = 1

    class << self
      def run_cli(argv)
        options = parse_args(argv)
        record = new.approve(
          project: options[:project],
          slice_id: options[:slice],
          draft_path: options[:draft],
          goal: options[:goal],
          response: options[:response],
          supersede: options[:supersede]
        )
        puts JSON.pretty_generate(record)
        0
      rescue GateError, OptionParser::ParseError, ArgumentError => e
        warn "[cw-design:approve] FAILED:\n#{e.message}"
        1
      end

      private

      def parse_args(argv)
        options = { response: 'Approved', supersede: false }
        parser = build_parser(options)
        parser.parse(argv.dup)
        require_cli_options(options)
        options
      end

      def build_parser(options)
        OptionParser.new do |opts|
          opts.banner = 'Usage: approve_design.rb --project DIR --slice ID --draft PATH --goal TEXT [options]'
          opts.on('--project DIR', 'Target project root') { |val| options[:project] = val }
          opts.on('--slice ID', 'Slice identifier (kebab-case)') { |val| options[:slice] = val }
          opts.on('--draft PATH', 'Path to design.md') { |val| options[:draft] = val }
          opts.on('--goal TEXT', 'One-line slice goal') { |val| options[:goal] = val }
          opts.on('--response TEXT', 'Human approval response') { |val| options[:response] = val }
          opts.on('--supersede', 'Bump revision for a changed approved draft') { options[:supersede] = true }
        end
      end

      def require_cli_options(options)
        %i[project slice draft goal].each do |key|
          if options[key].nil? || options[key].to_s.strip.empty?
            raise ArgumentError, "  - Missing required option --#{key}."
          end
        end
      end
    end

    def approve(project:, slice_id:, draft_path:, goal:, response: 'Approved', supersede: false) # rubocop:disable Metrics/ParameterLists
      project_root = validate_inputs(project, slice_id, goal)
      full_draft_path, relative_draft_path = validate_draft_location(project_root, draft_path)
      validate_draft_content(draft_path, project_root)

      raw_bytes = File.binread(full_draft_path)
      sha256 = Digest::SHA256.hexdigest(raw_bytes)
      title = extract_h1_title(raw_bytes)
      payload = {
        slice_id: slice_id,
        title: title,
        goal: goal,
        relative_draft_path: relative_draft_path,
        sha256: sha256,
        response: response,
        supersede: supersede
      }
      lock_state(project_root, payload)
    end

    private

    def validate_inputs(project, slice_id, goal)
      if project.nil? || !File.directory?(project.to_s)
        raise GateError, "  - Project directory does not exist: #{project}"
      end

      if slice_id.nil? || !SLICE_ID_PATTERN.match?(slice_id.to_s)
        raise GateError, "  - Invalid slice ID \"#{slice_id}\". Use lowercase kebab-case."
      end

      raise GateError, '  - Goal must be non-empty.' if goal.nil? || goal.to_s.strip.empty?

      File.realpath(project)
    end

    def validate_draft_location(project_root, draft_path)
      expanded = File.expand_path(draft_path.to_s, project_root)
      raise GateError, "  - Draft file not found: #{draft_path}" unless File.file?(expanded)

      resolved = File.realpath(expanded)
      unless resolved.start_with?("#{project_root}/")
        raise GateError, "  - Draft path resolves outside project root: #{draft_path}"
      end

      [resolved, resolved.delete_prefix("#{project_root}/")]
    end

    def validate_draft_content(draft_path, project_root)
      result = DraftValidator.new.validate(draft_path, project_root: project_root)
      return if result.ok

      details = result.issues.map do |issue|
        location = issue[:line].nil? ? 'File' : "Line #{issue[:line]}"
        "  - #{location}: #{issue[:message]}"
      end
      details << '  - Approval NOT recorded. Fix the draft and re-run approve_design.rb.'
      raise GateError, details.join("\n")
    end

    def extract_h1_title(raw_bytes)
      text = raw_bytes.dup.force_encoding(Encoding::UTF_8)
      heading_line = text.lines.find { |line| /\A#\s+\S/.match?(line) }
      heading_line.sub(/\A#\s+/, '').strip
    end

    def lock_state(project_root, payload)
      cw_dir = File.join(project_root, '.cw')
      FileUtils.mkdir_p(cw_dir)
      lock_path = File.join(cw_dir, '.lock')
      File.open(lock_path, File::CREAT | File::RDWR) do |lock_file|
        lock_file.flock(File::LOCK_EX)
        return update_state_file(cw_dir, payload)
      end
    end

    def update_state_file(cw_dir, payload)
      state_path = File.join(cw_dir, 'state.json')
      state = read_existing_state(state_path)
      slices = state['slices']
      existing = slices[payload[:slice_id]]
      record = build_or_reuse_record(existing, payload)
      return record if !existing.nil? && existing == record

      slices[payload[:slice_id]] = record
      state['active_slice'] = payload[:slice_id]
      atomic_write_json(cw_dir, state_path, state)
      record
    end

    def read_existing_state(state_path)
      unless File.exist?(state_path)
        return { 'schema_version' => SCHEMA_VERSION, 'active_slice' => nil,
                 'slices' => {} }
      end

      parsed = JSON.parse(File.read(state_path))
      if !parsed.is_a?(Hash) || !parsed['slices'].is_a?(Hash)
        raise GateError, '  - Existing .cw/state.json must be a JSON object with a "slices" object.'
      end

      parsed
    rescue JSON::ParserError => e
      raise GateError, "  - Existing .cw/state.json is malformed JSON: #{e.message}"
    end

    def build_or_reuse_record(existing, payload)
      existing_design = existing.is_a?(Hash) ? existing['design'] : nil
      return merge_slice_record(existing, payload, 1) unless existing_design.is_a?(Hash)

      same_sha = existing_design['sha256'] == payload[:sha256]
      resolve_existing_approval(existing, existing_design, payload, same_sha)
    end

    def resolve_existing_approval(existing, existing_design, payload, same_sha)
      return existing if same_sha && !payload[:supersede]

      if same_sha && payload[:supersede]
        raise GateError, '  - Draft is unchanged since the locked revision; --supersede requires new changes.'
      end

      unless payload[:supersede]
        short_sha = existing_design['sha256'].to_s[0, 12]
        revision = existing_design['revision'].to_i
        slice_id = payload[:slice_id]
        line1 = "  - Slice \"#{slice_id}\" is already approved (revision #{revision}, sha256: #{short_sha}...)."
        line2 = "  - Re-run with --supersede to bump revision to #{revision + 1}."
        raise GateError, "#{line1}\n#{line2}"
      end

      next_revision = existing_design['revision'].to_i + 1
      merge_slice_record(existing, payload, next_revision)
    end

    def merge_slice_record(existing, payload, revision)
      base = existing.is_a?(Hash) ? existing.dup : {}
      base['slice_id'] = payload[:slice_id]
      base['title'] = payload[:title]
      base['goal'] = payload[:goal]
      base['status'] = 'design_approved'
      base['design'] = {
        'path' => payload[:relative_draft_path],
        'sha256' => payload[:sha256],
        'revision' => revision,
        'approved_at' => Time.now.utc.iso8601,
        'human_response' => payload[:response]
      }
      base
    end

    def atomic_write_json(cw_dir, state_path, state)
      temp_file = Tempfile.create(['.state-', '.json'], cw_dir)
      begin
        temp_file.write("#{JSON.pretty_generate(state)}\n")
        temp_file.close
        File.rename(temp_file.path, state_path)
      rescue StandardError
        FileUtils.rm_f(temp_file.path)
        raise
      end
    end
  end
end

exit(CwDesign::DesignApprover.run_cli(ARGV)) if __FILE__ == $PROGRAM_NAME
