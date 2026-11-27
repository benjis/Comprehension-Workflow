# frozen_string_literal: true

require 'open3'
require 'rubygems/package'
require 'zlib'
require_relative 'source_identity'
require_relative 'record_fields'

module ComprehensionWorkflow
  # Reads the delivered source directly from its Git object or retained archive.
  class AttemptSource
    include RecordFields

    # @param store [ArtifactStore] target project
    # @param source [Hash, nil] exact candidate Source Identity, or nil for capture from the working tree
    def initialize(store, source)
      @store = store
      @source = source
    end

    # @param range [Hash] project-relative path, line range and full-file SHA-256
    # @return [String] verbatim UTF-8 source lines, including indentation and line endings
    def excerpt(range)
      path = text(object(range), 'path')
      bytes = file_text(path)
      assert(Digest::SHA256.hexdigest(bytes) == range['sha256'], "Source digest does not match #{path}")
      lines = bytes.lines
      first, last = range.values_at('start_line', 'end_line')
      assert(first.is_a?(Integer) && last.is_a?(Integer) && first.positive? &&
             last.between?(first, lines.size), "Source range is outside #{path}")
      lines[(first - 1)...last].join
    end

    # @param path [String] project-relative source path
    # @return [String] UTF-8 text from the exact candidate or capture workspace
    def file_text(path)
      @store.project_path(path)
      bytes = source_bytes(path).dup.force_encoding(Encoding::UTF_8)
      assert(bytes.valid_encoding?, "Source is not UTF-8: #{path}")
      bytes
    end

    private

    def source_bytes(path)
      return @files[path] if @files&.key?(path)

      return (@files ||= {})[path] = working_bytes(path) unless @source

      SourceIdentity.new(@store).validate!(@source)
      bytes = @source['kind'] == 'git_commit' ? git_bytes(path) : snapshot_bytes(path)
      (@files ||= {})[path] = bytes
    end

    def working_bytes(path)
      filename = @store.project_path(path)
      assert(File.file?(filename), "Source is missing from the working tree: #{path}")
      File.binread(filename)
    rescue Errno::ENOENT, Errno::EACCES
      raise ArtifactError, "Source is unavailable in the working tree: #{path}"
    end

    def git_bytes(path)
      absolute = @store.project_path(path)
      covered = @source.fetch('scope').any? do |entry|
        base = @store.project_path(entry)
        absolute == base || absolute.start_with?("#{base}/")
      end
      assert(covered, "Source is outside candidate scope: #{path}")
      object = "#{@source.fetch('commit')}:#{path}"
      bytes, _, status = Open3.capture3('git', '-C', @store.project, 'cat-file', 'blob', object, binmode: true)
      assert(status.success?, "Source does not exist in the verified commit: #{path}")
      bytes
    end

    def snapshot_bytes(path)
      manifest = @source.fetch('files').find { |entry| entry['path'] == path }
      assert(manifest, "Source is outside candidate manifest: #{path}")
      snapshot = @source.fetch('snapshot')
      bytes = retained_bytes(snapshot, manifest, path)
      assert(Digest::SHA256.hexdigest(bytes) == manifest['sha256'], "Snapshot source digest does not match #{path}")
      bytes
    rescue Gem::Package::TarInvalidError, Zlib::Error, EOFError, ArgumentError
      raise ArtifactError, "Cannot read #{path} from the retained snapshot. Use a tar or gzip-compressed tar archive."
    end

    def retained_bytes(snapshot, manifest, path)
      filename = @store.project_path(snapshot.fetch('path'))
      return File.binread(filename) if snapshot['sha256'] == manifest['sha256']

      File.open(filename, 'rb') do |file|
        compressed = file.read(2) == "\x1F\x8B".b
        file.rewind
        compressed ? Zlib::GzipReader.wrap(file) { |io| read_tar(io, path) } : read_tar(file, path)
      end
    end

    def read_tar(io, path)
      bytes = nil
      Gem::Package::TarReader.new(io) do |archive|
        archive.each do |entry|
          next unless entry.full_name.delete_prefix('./') == path

          assert(entry.file? && !bytes, "Expected one regular snapshot entry for #{path}")
          bytes = entry.read
        end
      end
      assert(bytes, "Source is missing from the retained snapshot: #{path}")
      bytes
    end
  end
end
