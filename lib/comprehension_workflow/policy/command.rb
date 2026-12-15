# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'json'
require 'tempfile'
require_relative '../artifact_store'
require_relative 'store'
require_relative '../record_fields'
require_relative '../implementation/source_identity'

module ComprehensionWorkflow
  module Policy
    # Reads personal preferences and applies exact, approved edits to one Markdown file.
    class Command
      include RecordFields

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
        when 'propose' then propose(json_document(parameters))
        when 'apply' then apply(parameters.shift, json_document(parameters))
        else @policy.read(*args)
        end
      rescue SystemCallError, ArgumentError, EncodingError => e
        raise ArtifactError, "Personal policy: #{e.message}"
      end

      private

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
        proposal(input, path, policy_bytes(path))
      end

      def apply(approval, input)
        path = target_path(input)
        assert(input.key?('before'), 'Expected an exact Personal Policy proposal')
        expected = proposal(input, path, input['before'])
        assert(input == expected && approval == expected['approval_sha256'],
               'The approval digest does not match this proposal and configured target')

        File.open(File.realpath(@policy.policy_directory), File::RDONLY) do |directory|
          assert(directory.flock(File::LOCK_EX), 'Cannot lock the Personal Policy directory')
          apply_checked(path, expected)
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

      def proposal(input, path, before)
        operation = input['operation']
        content = input['content']
        assert(OPERATIONS.include?(operation), 'Expected add, clarify, replace, consolidate, or retire')
        assert(content.is_a?(String) && content.valid_encoding?, 'Policy content must be valid UTF-8 Markdown')
        assert(before.is_a?(String) || (before.nil? && operation == 'add'), 'Only add can create a new policy file')
        assert(content != before, 'The proposal must change the policy file')

        result = { 'target' => input['target'], 'path' => path, 'operation' => operation,
                   'before' => before, 'content' => content }
        result.merge('approval_sha256' => Digest::SHA256.hexdigest(JSON.generate(result)))
      end

      def target_path(input)
        target = input['target']
        assert(target.is_a?(String) && TARGET.match?(target),
               'Target must be a valid Markdown path under policies/ (e.g., policies/design.md)')
        configured = @policy.policy_directory
        assert(configured, 'Set up a Personal Policy with cw init or set CW_PERSONAL_POLICY_DIR')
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
