# frozen_string_literal: true

require 'open3'
require_relative 'design_index_document'
require_relative 'record_fields'
require_relative 'attempt_source'

module ComprehensionWorkflow
  # Checks the Markdown and source references for one Implementation Attempt.
  class ExplanationEvidence
    include RecordFields

    TARGET_FIELDS = FocusContext::TARGET_FIELDS
    SECTION = /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/

    # Identifies an expected Markdown artifact that has not been saved.
    class Missing < ArtifactError; end

    # @param store [ArtifactStore] target project and slice
    # @param path [String] exact Implementation Attempt path
    # @param implementation [Hash] checked Implementation Record
    # @param selection [Hash] checked C3 Selection reference and record
    # @param focus [Array<Hash>] effective Focus for the Approved Design
    def initialize(store, path, implementation, selection, focus)
      @store = store
      @path = path
      @implementation = implementation
      @selection = selection
      @focus = focus
    end

    # @return [Hash] checked explanation artifact, target entries and section names
    def read
      record = object(@implementation['comprehension'])
      check_identity(record)
      artifact = object(record['artifact'])
      sections = read_sections(artifact)
      entries = index_entries(items(record, 'targets'))
      { 'artifact' => artifact, 'sections' => sections, 'entries' => entries }
    end

    # @param entry [Hash] target mapping from the Implementation Record
    # @param target [Hash] effective Focus for that target
    # @param sections [Array<String>] headings in the checked Markdown
    # @return [void]
    def check_target(entry, target, sections)
      assert(entry['level'] == target['level'], 'Explanation level does not match effective Focus')
      section = text(entry, 'section')
      assert(SECTION.match?(section) && sections.count(section) == 1, 'Explanation section is missing or ambiguous')
      ranges = items(entry, 'source_ranges')
      assert(!ranges.empty?, 'Explanation needs at least one candidate source range')
      ranges.each { |range| check_range(object(range)) }
      ids = entry.fetch('test_run_ids', [])
      assert(ids.is_a?(Array) && ids.uniq == ids, 'test_run_ids must be a list of unique IDs')
      runs = @implementation.fetch('test_runs').map { |run| run.fetch('id') }
      assert((ids - runs).empty?, 'Explanation references a test run outside this attempt')
    end

    private

    def check_identity(record)
      assert(record['implementation'] == @path, 'Explanation belongs to a different Implementation Attempt')
      source = @implementation['source']
      assert(source && record['source_sha256'] == PolicySnapshot.digest(source),
             'Explanation Source Identity does not match this candidate')
      expected = { 'path' => @selection.fetch('path'), 'sha256' => @selection.dig('record', 'selection_sha256') }
      assert(record['selection'] == expected, 'Explanation Selection identity does not match the current C3 Selection')
    end

    def read_sections(artifact)
      path = text(artifact, 'path')
      directory = Regexp.escape(@path.delete_suffix('.json'))
      assert(%r{\A#{directory}/[^/]+\.md\z}.match?(path), 'Explanation must be Markdown evidence under this attempt')
      raise Missing, 'Explanation artifact is missing' unless @store.exist?(path)

      bytes = @store.read(path)
      assert(Digest::SHA256.hexdigest(bytes) == artifact['sha256'], 'Explanation artifact digest does not match')
      markdown = bytes.force_encoding(Encoding::UTF_8)
      assert(markdown.valid_encoding?, 'Explanation artifact must be UTF-8')
      DesignIndexDocument.new(markdown).headings.map { |heading| heading.fetch(:title) }
    end

    def index_entries(entries)
      expected = @focus.map { |target| target.values_at(*TARGET_FIELDS) }
      entries.each_with_object({}) do |entry, index|
        key = object(entry).values_at(*TARGET_FIELDS)
        assert(expected.include?(key), 'Explanation references an unknown Focus Target')
        assert(!index.key?(key), 'Explanation repeats a Focus Target')
        index[key] = entry
      end
    end

    def check_range(range)
      if @implementation.dig('comprehension', 'code_aligned')
        @attempt_source ||= AttemptSource.new(@store, @implementation.fetch('source'))
        @attempt_source.excerpt(range)
        return
      end

      path = text(range, 'path')
      @store.project_path(path)
      bytes = source_bytes(path)
      assert(Digest::SHA256.hexdigest(bytes) == range['sha256'], "Source digest does not match #{path}")
      first, last = range.values_at('start_line', 'end_line')
      assert(first.is_a?(Integer) && last.is_a?(Integer) && first.positive? &&
             last.between?(first, bytes.lines.size), "Source range is outside #{path}")
    end

    def source_bytes(path)
      source = @implementation.fetch('source')
      return git_source(source, path) if source['kind'] == 'git_commit'

      entry = source.fetch('files').find { |file| file['path'] == path }
      assert(entry, "Source #{path} is outside the candidate manifest")
      filename = @store.project_path(path)
      assert(File.file?(filename), "Source #{path} is unavailable; restore its snapshot")
      bytes = File.binread(filename)
      assert(Digest::SHA256.hexdigest(bytes) == entry['sha256'],
             "Source #{path} does not match the candidate manifest; restore its snapshot")
      bytes
    end

    def git_source(source, path)
      absolute = @store.project_path(path)
      assert(source.fetch('scope').any? { |entry| in_scope?(absolute, entry) },
             "Source #{path} is outside the candidate scope")
      object_name = "#{source.fetch('commit')}:./#{path}"
      bytes, _, status = Open3.capture3(SourceIdentity::GIT_ENV, 'git', '-C', @store.project,
                                        'cat-file', 'blob', object_name, binmode: true)
      assert(status.success?, "Source #{path} is unavailable in the candidate commit")
      bytes
    end

    def in_scope?(absolute, entry)
      directory = @store.project_path(entry)
      absolute == directory || absolute.start_with?("#{directory}/")
    end
  end
end
