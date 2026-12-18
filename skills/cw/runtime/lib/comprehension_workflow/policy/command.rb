# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'json'
require 'open3'
require 'tempfile'
require_relative '../artifact_store'
require_relative 'store'
require_relative '../record_fields'
require_relative '../implementation/source_identity'

module ComprehensionWorkflow
  module Policy
    # Builds unified diffs and persists pending proposal scratch files for Policy::Command.
    module ProposalSupport
      private

      def pending_path(sha)
        File.join(File.dirname(File.realpath(@policy.policy_directory)), '.pending', "#{sha}.json")
      end

      def save_pending(path, record)
        FileUtils.mkdir_p(File.dirname(path), mode: 0o700)
        Tempfile.create('.proposal-', File.dirname(path), binmode: true) do |file|
          file.write("#{JSON.pretty_generate(record)}\n")
          file.close
          File.rename(file.path, path)
        end
      end

      def load_pending(approval)
        assert(ArtifactStore::DIGEST.match?(approval.to_s), 'Expected a 64-character approval SHA-256 digest')
        path = pending_path(approval)
        assert(File.file?(path), 'The approval digest does not match a pending proposal in this configured package')
        JSON.parse(File.binread(path), object_class: UniqueJsonObject)
      rescue JSON::ParserError
        raise ArtifactError, 'The pending proposal record is unreadable'
      end

      def remove_pending(approval)
        path = pending_path(approval)
        FileUtils.rm_f(path)
        dir = File.dirname(path)
        Dir.rmdir(dir) if File.directory?(dir) && Dir.empty?(dir)
      rescue SystemCallError
        nil
      end

      def resolve_content(input, before)
        if input.key?('rule')
          assert(!input.key?('content'), 'Supply either content or rule, not both')
          assert(input['operation'] == 'add', 'Rule append mode requires operation "add"')
          append_rule(input.fetch('target'), input['rule'], before)
        else
          content = input['content']
          assert(content.is_a?(String) && content.valid_encoding?, 'Policy content must be valid UTF-8 Markdown')
          content
        end
      end

      def append_rule(target, rule, before)
        assert(rule.is_a?(String) && rule.valid_encoding? && !rule.strip.empty?,
               'rule: expected nonempty UTF-8 Markdown')
        normalized = "#{rule.rstrip}\n"
        return "#{default_heading(target)}\n#{normalized}" if before.nil?
        return normalized if before.empty?

        before.end_with?("\n") ? "#{before}#{normalized}" : "#{before}\n#{normalized}"
      end

      def default_heading(target)
        stem = File.basename(target, '.md').tr('_-', ' ').split.map(&:capitalize).join(' ')
        "# #{stem}\n"
      end

      def unified_diff(target, before, content)
        Tempfile.create(['before-', '.md'], binmode: true) do |from|
          Tempfile.create(['after-', '.md'], binmode: true) do |to|
            from.write(before.to_s)
            to.write(content)
            from.close
            to.close
            out, err, status = Open3.capture3('diff', '-u', '--label', "a/#{target}", '--label', "b/#{target}",
                                              from.path, to.path)
            assert([0, 1].include?(status.exitstatus), "diff failed: #{err.strip}")
            out
          end
        end
      end
    end

    # Reads personal preferences and applies exact, approved edits to one Markdown file.
    class Command
      include RecordFields
      include ProposalSupport

      TARGET = %r{
        \Apolicies/(?:
          (?:design|implementation|walkthrough)/[a-z0-9][a-z0-9._-]* |
          implementation/[a-z][a-z0-9-]*/[a-z0-9][a-z0-9._-]* |
          [a-z][a-z0-9]*(?:[-_][a-z0-9._-]+)*
        )\.md\z
      }x
      OPERATIONS = %w[add clarify replace consolidate retire].freeze
      STARTER_FILES = { 'design' => "# Design\n", 'implementation' => "# Implementation\n",
                        'walkthrough' => "# Walkthrough\n" }.freeze

      # @param store [ArtifactStore, nil] selected slice, if available
      # @param project [String] target project for a standalone policy operation
      def initialize(store = nil, project: Dir.pwd)
        @store = store
        @project = store ? store.project : File.realpath(project)
        assert(File.directory?(@project), 'Target project must be a directory')
        @policy = Store.new(@project)
      end

      # @param args [Array<String>] policy selection, proposal, or approved edit arguments
      # @return [Array<Hash>, Hash] selected files, exact proposal, or applied edit reference
      def run(args)
        action, *parameters = args
        case action
        when 'inspect' then @policy.report(*parameters)
        when 'init' then initialize_package(parameters)
        when 'propose' then propose_command(parameters)
        when 'apply' then apply_command(parameters)
        else @policy.read(*args)
        end
      rescue SystemCallError, ArgumentError, EncodingError => e
        raise ArtifactError, "Personal policy: #{e.message}"
      end

      private

      def propose_command(parameters)
        init = parameters.delete('--init')
        policies_dir = @policy.policy_directory
        initialize_package([]) if init && (policies_dir.nil? || !File.exist?(policies_dir))
        propose(json_document(parameters))
      end

      def apply_command(parameters)
        assert(parameters.one?, 'Use personal-policy apply APPROVED_SHA256')
        apply(parameters.first)
      end

      def initialize_package(parameters)
        assert(parameters.empty?, 'Use init without arguments. Set CW_PERSONAL_POLICY_DIR to choose another directory.')
        path = File.join(@policy.configuration.fetch('directory'), 'policies')
        directory = resolve_for_creation(path)
        protect_distribution(directory)
        files = STARTER_FILES.to_h { |name, contents| [File.join(directory, "#{name}.md"), contents] }
        missing = files.reject { |file, _contents| File.exist?(file) || File.symlink?(file) }
        missing.each_key { |file| protect_candidate(file) }
        FileUtils.mkdir_p(directory, mode: 0o700)
        assert(File.realpath(path) == directory, 'The Personal Policy directory changed during initialization')
        created = missing.filter_map { |file, contents| create_starter(file, contents) }
        @policy.report.merge('created' => created)
      end

      def resolve_for_creation(path)
        tail = []
        until File.exist?(path) || File.symlink?(path)
          tail.unshift(File.basename(path))
          path = File.dirname(path)
        end
        File.join(File.realpath(path), *tail)
      end

      def create_starter(path, contents)
        File.open(path, File::WRONLY | File::CREAT | File::EXCL, 0o600) { |file| file.write(contents) }
        path
      rescue Errno::EEXIST
        nil
      end

      def json_document(parameters)
        assert(parameters.size <= 1, 'Expected one Personal Policy JSON file or standard input')
        file = parameters.first
        bytes = file.nil? || file == '-' ? $stdin.binmode.read : File.binread(file)
        object(JSON.parse(bytes, object_class: UniqueJsonObject))
      end

      def propose(input)
        path = target_path(input)
        before = policy_bytes(path)
        record = build_proposal(input, path, before, resolve_content(input, before))
        pending = pending_path(record.fetch('approval_sha256'))
        protect_candidate(pending)
        save_pending(pending, record)
        record.merge('diff' => unified_diff(input.fetch('target'), before, record.fetch('content')))
      end

      def apply(approval)
        stored = load_pending(approval)
        path = target_path(stored)
        expected = build_proposal(stored, path, stored['before'], stored['content'])
        assert(stored['path'] == path && approval == expected['approval_sha256'],
               'The approval digest does not match this proposal and configured target')

        File.open(File.realpath(@policy.policy_directory), File::RDONLY) do |directory|
          assert(directory.flock(File::LOCK_EX), 'Cannot lock the Personal Policy directory')
          result = apply_checked(path, expected)
          remove_pending(approval)
          result
        end
      end

      def apply_checked(path, expected)
        before, content = expected.values_at('before', 'content')
        current = policy_bytes(path)
        result = expected.slice('path', 'operation', 'approval_sha256')
        return result.merge('status' => 'already_applied') if current == content

        assert(current == before, "#{path}: policy changed since proposal; review a new proposal")
        protect_candidate(path)
        write_policy(path, before, content)
        result.merge('status' => 'applied')
      end

      def build_proposal(input, path, before, content)
        operation = input['operation']
        assert(OPERATIONS.include?(operation), 'Expected add, clarify, replace, consolidate, or retire')
        assert(before.is_a?(String) || (before.nil? && operation == 'add'), 'Only add can create a new policy file')
        assert(content != before, 'The proposal must change the policy file')

        record = { 'target' => input['target'], 'path' => path, 'operation' => operation,
                   'before' => before, 'content' => content }
        record.merge('approval_sha256' => Digest::SHA256.hexdigest(JSON.generate(record)))
      end

      def target_path(input)
        target = input['target']
        assert(target.is_a?(String) && TARGET.match?(target),
               'Target must be a valid Markdown path under policies/ (e.g., policies/design.md)')
        configured = @policy.policy_directory
        assert(configured, 'Set up a Personal Policy with cw policy init or set CW_PERSONAL_POLICY_DIR')
        directory = File.realpath(configured)
        assert(File.directory?(directory), "#{directory}: expected a policies directory")
        protect_distribution(directory)
        File.join(directory, target.delete_prefix('policies/'))
      end

      def protect_distribution(directory)
        runtime = File.realpath('../..', __dir__)
        distribution = File.basename(runtime) == 'runtime' ? File.dirname(runtime) : runtime
        assert(directory != distribution && !directory.start_with?("#{distribution}/"),
               'Keep personal policy files outside the Comprehension Workflow distribution')
      end

      def protect_candidate(path)
        project = "#{@project}/"
        return unless path.start_with?(project)

        relative = path.delete_prefix(project)
        candidate_stores.each do |store|
          scope = latest_scope(store)
          covered = Implementation::SourceIdentity.new(store).covers_path?(scope, relative)
          assert(!covered, "#{path}: policy file overlaps the candidate Source Identity; use a directory outside it")
        end
      end

      def candidate_stores
        return [@store] if @store

        ArtifactStore.slice_ids(@project).map { |id| ArtifactStore.new(@project, id) }
      end

      def latest_scope(store)
        version = store.versions.last
        return [] unless version

        attempt = store.numbered("versions/#{version}/implementation").reverse_each.lazy
                       .map { |entry| store.record(entry) }.find { |entry| entry.key?('source') }
        attempt ? attempt.fetch('source').fetch('scope') : []
      end

      def policy_bytes(path)
        assert(File.lstat(path).file?, "#{path}: expected a regular policy file")
        bytes = File.binread(path).force_encoding(Encoding::UTF_8)
        assert(bytes.valid_encoding?, "#{path}: expected valid UTF-8")
        bytes
      rescue Errno::ENOENT
        nil
      end

      def write_policy(path, before, content)
        FileUtils.mkdir_p(File.dirname(path), mode: 0o700) unless before
        Tempfile.create('.policy-', File.dirname(path), binmode: true) do |file|
          file.write(content)
          file.chmod(File.lstat(path).mode & 0o777) if before
          file.close
          assert(policy_bytes(path) == before, "#{path}: policy changed since proposal; review a new proposal")
          before ? File.rename(file.path, path) : File.link(file.path, path)
        end
      end
    end
  end
end
