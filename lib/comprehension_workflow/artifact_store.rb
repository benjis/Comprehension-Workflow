# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'json'
require 'tempfile'
require_relative 'artifact_error'

# Persistence and validation for the Comprehension Workflow.
module ComprehensionWorkflow
  # Resolves slice paths and serializes atomic writes for cooperating processes.
  class ArtifactStore
    SLICE_ID = /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/
    VERSION = /\Av[1-9]\d*\.(?:0|[1-9]\d*)\z/
    DIGEST = /\A[0-9a-f]{64}\z/

    attr_reader :project, :slice_id, :root

    # @param project [String] existing target project directory
    # @param slice_id [String] identifier used as the slice directory name
    def initialize(project, slice_id)
      raise ArtifactError, 'Invalid slice ID' unless slice_id.is_a?(String) && SLICE_ID.match?(slice_id)

      @project = File.realpath(project)
      raise ArtifactError, 'Target project must be a directory' unless File.directory?(@project)

      @slice_id = slice_id
      @root = safe_path(@project, ".comprehension-workflow/implementation-slices/#{slice_id}")
    end

    # @yieldreturn [Object] result of a single serialized artifact mutation
    # @return [Object] the block result
    def synchronize
      ensure_open!
      FileUtils.mkdir_p(root)
      File.open(path('.artifact-lock'), File::RDWR | File::CREAT, 0o600) do |lock|
        lock.flock(File::LOCK_EX)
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
    def record(relative)
      value = JSON.parse(read(relative))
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

    # @param version [String] design version
    # @return [Hash] reference to the exact stored draft bytes
    def design(version)
      raise ArtifactError, 'Invalid design version' unless VERSION.match?(version)

      relative = "versions/#{version}/draft.md"
      bytes = read(relative)
      raise ArtifactError, "#{relative}: expected a nonempty UTF-8 design" if bytes.force_encoding('UTF-8').strip.empty?

      {
        'slice_id' => slice_id, 'version' => version, 'path' => relative,
        'sha256' => Digest::SHA256.hexdigest(bytes)
      }
    rescue ArgumentError
      raise ArtifactError, "#{relative}: expected valid UTF-8"
    end

    # @return [Array<String>] versions ordered by major and minor number
    def versions
      persisted_paths.filter_map { |relative| %r{\Aversions/([^/]+)/}.match(relative)&.[](1) }
                     .grep(VERSION).uniq.sort_by { |version| version.delete_prefix('v').split('.').map(&:to_i) }
    end

    # @param directory [String] directory relative to the slice
    # @return [Array<String>] numbered JSON paths in numeric order
    def numbered(directory)
      names = children(directory).grep(/\A[1-9]\d*\.json\z/).sort_by(&:to_i)
      names.map { |name| "#{directory}/#{name}" }
    end

    private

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
