# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'json'
require 'tempfile'
require_relative 'artifact_error'
require_relative 'design/version'

# Persistence and validation for the Comprehension Workflow.
module ComprehensionWorkflow
  # Resolves slice paths and serializes atomic writes for cooperating processes.
  class ArtifactStore
    SLICE_ID = /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/
    VERSION = Design::Version::ANY
    DIGEST = /\A[0-9a-f]{64}\z/
    SLICE_DIRECTORY = '.comprehension-workflow/implementation-slices'

    attr_reader :project, :slice_id, :root

    # @param project [String] target project directory
    # @return [Array<String>] possible slice IDs in display order
    def self.slice_ids(project)
      directory = File.realpath(project)
      SLICE_DIRECTORY.split('/').each do |part|
        directory = File.join(directory, part)
        stat = File.lstat(directory)
        raise ArtifactError, "Expected a directory for workflow records: #{directory}" unless stat.directory?
      end
      Dir.children(directory).grep(SLICE_ID).sort
    rescue Errno::ENOENT
      []
    end

    # @param project [String] existing target project directory
    # @param slice_id [String] identifier used as the slice directory name
    def initialize(project, slice_id)
      raise ArtifactError, 'Invalid slice ID' unless slice_id.is_a?(String) && SLICE_ID.match?(slice_id)

      @project = File.realpath(project)
      raise ArtifactError, 'Target project must be a directory' unless File.directory?(@project)

      @slice_id = slice_id
      @root = safe_path(@project, "#{SLICE_DIRECTORY}/#{slice_id}")
      raise ArtifactError, "Expected a slice directory: #{@root}" if File.exist?(@root) && !File.directory?(@root)
    end

    # @yieldreturn [Object] result of a single serialized artifact mutation
    # @return [Object] the block result
    def synchronize(&)
      ensure_open!
      with_slice_lock do
        ensure_open!
        yield
      end
    end

    # @return [Array<String>] durable paths, excluding lock and temporary files
    def persisted_paths
      Dir.glob('**/*', File::FNM_DOTMATCH, base: root).select do |relative|
        name = File.basename(relative)
        next false if %w[.artifact-lock .DS_Store].include?(name) || name.start_with?('.artifact-')

        filename = File.join(root, relative)
        File.symlink?(filename) || File.file?(filename)
      end
    end

    # @param relative [String] artifact path within the slice
    # @return [String] a checked absolute path
    def path(relative)
      safe_path(root, relative)
    end

    # @param relative [String] source, test, snapshot, or working directory path
    # @return [String] a checked absolute path within the target project
    def project_path(relative)
      return project if relative == '.'
      raise ArtifactError, 'Expected a project-relative path' unless relative.is_a?(String)

      safe_path(project, relative.delete_suffix('/'))
    end

    # @param relative [String] artifact path within the slice
    # @return [Boolean] whether the artifact exists
    def exist?(relative)
      File.exist?(path(relative))
    end

    # @param relative [String] artifact path within the slice
    # @return [String] exact artifact bytes
    def read(relative)
      filename = path(relative)
      raise ArtifactError, "#{relative}: expected an existing file" unless File.file?(filename)

      File.binread(filename)
    end

    # @param relative [String] JSON artifact path within the slice
    # @return [Hash] the decoded record
    def record(relative, **)
      value = JSON.parse(read(relative), **)
      raise ArtifactError, "#{relative}: expected a JSON object" unless value.is_a?(Hash)

      value
    rescue JSON::ParserError => e
      raise ArtifactError, "#{relative}: #{e.message}"
    end

    # @param relative [String] artifact path within the slice
    # @param bytes [String] exact bytes to save
    # @param replace [Boolean] whether this record is still in progress
    # @return [String] the saved relative path
    def save(relative, bytes, replace: false)
      ensure_open!
      save_bytes(relative, bytes, replace:)
    end

    # @param version [String] design version
    # @return [Hash] reference to the exact stored draft bytes
    def design(version)
      read_design(version).first
    end

    # @param version [String] design version
    # @param bytes [String] original bytes intended for the draft
    # @return [String] storage path after validating the version and contents
    def checked_draft_path(version, bytes)
      raise ArtifactError, 'Invalid design version' unless Design::Version::INTEGER.match?(version)
      unless bytes.is_a?(String) && nonempty_utf8?(bytes.dup.force_encoding(Encoding::UTF_8))
        raise ArtifactError, 'Expected a nonempty UTF-8 draft'
      end

      "versions/#{version}/#{version}.md"
    end

    # @param version [String] design version
    # @return [Array<Hash, String>] identity and the same draft bytes as validated UTF-8
    def read_design(version)
      relative = design_path(version)
      bytes = read(relative).force_encoding(Encoding::UTF_8)
      raise ArtifactError, "#{relative}: expected a nonempty UTF-8 design" unless nonempty_utf8?(bytes)

      identity = {
        'slice_id' => slice_id, 'version' => version, 'path' => relative,
        'sha256' => Digest::SHA256.hexdigest(bytes)
      }
      [identity, bytes]
    end

    # @return [Array<String>] versions ordered by version number
    def versions
      persisted_paths.filter_map { |relative| %r{\Aversions/([^/]+)/}.match(relative)&.[](1) }
                     .grep(VERSION).uniq.sort_by { |version| Design::Version.sort_key(version) }
    end

    # @param directory [String] directory relative to the slice
    # @return [Array<String>] numbered JSON paths in numeric order
    def numbered(directory)
      names = children(directory).grep(/\A[1-9]\d*\.json\z/).sort_by(&:to_i)
      names.map { |name| "#{directory}/#{name}" }
    end

    private

    def save_bytes(relative, bytes, replace:)
      return relative if exist?(relative) && read(relative) == bytes.b
      raise ArtifactError, "#{relative}: existing artifact would be overwritten" if exist?(relative) && !replace

      filename = path(relative)
      FileUtils.mkdir_p(File.dirname(filename))
      Tempfile.create('.artifact-', File.dirname(filename), binmode: true) do |file|
        file.write(bytes)
        file.flush
        file.fsync
        File.rename(file.path, filename)
      end
      raise ArtifactError, "#{relative}: read-back mismatch" unless read(relative) == bytes.b

      relative
    end

    def with_slice_lock(&)
      return yield if @lock_owner == Thread.current

      FileUtils.mkdir_p(root)
      File.open(path('.artifact-lock'), File::RDWR | File::CREAT, 0o600) do |lock|
        lock.flock(File::LOCK_EX)
        hold_lock(&)
      end
    end

    def hold_lock
      @lock_owner = Thread.current
      yield
    ensure
      @lock_owner = nil
    end

    def design_path(version)
      raise ArtifactError, 'Invalid design version' unless Design::Version.valid?(version)

      legacy = "versions/#{version}/draft.md"
      exist?(legacy) ? legacy : "versions/#{version}/#{version}.md"
    end

    def nonempty_utf8?(bytes)
      bytes.valid_encoding? && !bytes.strip.empty?
    end

    def ensure_open!
      raise ArtifactError, 'the completed slice is closed' if exist?('completion.json')
    end

    def children(directory)
      filename = path(directory)
      File.directory?(filename) ? Dir.children(filename) : []
    end

    def safe_path(base, relative)
      unless relative.is_a?(String) && !relative.empty? && !relative.include?("\0")
        raise ArtifactError, 'Expected a nonempty relative path'
      end

      parts = relative.split('/', -1)
      raise ArtifactError, "Invalid relative path: #{relative}" if parts.intersect?(['', '.', '..'])

      # Reject symlinks before opening a file, including links in its parent directories.
      parts.reduce(base) do |parent, part|
        candidate = File.join(parent, part)
        raise ArtifactError, "Symlink in artifact or project path: #{relative}" if File.symlink?(candidate)

        candidate
      end
    end
  end
end
