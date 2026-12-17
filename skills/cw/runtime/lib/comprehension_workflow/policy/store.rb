# frozen_string_literal: true

require 'pathname'
require_relative '../record_fields'

module ComprehensionWorkflow
  module Policy
    # Selects developer-owned Markdown for one authoring phase.
    class Store
      LANGUAGE = /\A[a-z][a-z0-9]*(?:-[a-z0-9]+)*\z/
      PHASES = %w[design implementation walkthrough].freeze
      NON_LANGUAGE_PHASES = %w[design walkthrough].freeze
      SUBDIR_FILE = /\A[a-z0-9][a-z0-9._-]*\.md\z/i
      LANG_PREFIXED = /\A([a-z][a-z0-9]*(?:-[a-z0-9]+)*)[-_][a-z0-9][a-z0-9._-]*\.md\z/
      PREVIEW_MAX_BYTES = 4096

      # @param project [String] target project directory for relative configuration
      # @param directory [String, nil] configured policy package directory
      def initialize(project, directory: ENV.fetch('CW_PERSONAL_POLICY_DIR', nil))
        @project = project
        @directory = directory
      end

      # @return [Hash] policy package directory, discovery source, and configuration status
      def configuration
        if @directory
          raise ArtifactError, 'CW_PERSONAL_POLICY_DIR is empty. Set a directory or unset it for defaults.' if
            @directory.strip.empty?

          return { 'directory' => File.expand_path(@directory, @project), 'source' => 'environment',
                   'configured' => true }
        end

        directory = File.join(Dir.home, '.config', 'comprehension-workflow')
        configured = File.exist?(directory) || File.symlink?(directory)
        { 'directory' => directory, 'source' => 'default', 'configured' => configured }
      end

      # @param phase [String, nil] optional phase whose policy contents to show
      # @param languages [Array<String>] requested implementation languages
      # @return [Hash] read-only configuration, applicable files, ignored files, and read errors
      def report(phase = nil, *languages)
        config = configuration
        directory = File.join(config.fetch('directory'), 'policies')
        files, ignored, errors = scan_policies(directory, config.fetch('configured'))
        selected = phase ? select_paths(directory, phase, languages, all_languages: false) : []
        rules = read_selected_for_report(selected, errors)
        config.merge('files' => files, 'ignored_files' => ignored,
                     'applies_to' => applicability(directory, files), 'rules' => rules, 'errors' => errors)
      end

      # @param phase [String] design, implementation or walkthrough
      # @param languages [Array<String>] implementation language slugs
      # @return [Array<Hash>] absolute paths and UTF-8 contents of applicable files
      # @raise [ArtifactError] if the selection or configured package cannot be read
      def read(phase = nil, *languages)
        validate_selection!(phase, languages)
        root = policy_directory
        return [] unless root
        raise Errno::ENOENT, root unless File.directory?(root)

        select_paths(root, phase, languages).map { |path| read_policy(path) }
      rescue SystemCallError, ArgumentError, EncodingError => e
        source = @directory ? 'CW_PERSONAL_POLICY_DIR' : 'Personal Policy'
        raise ArtifactError, "#{source}: #{e.message}"
      end

      # @param phase [String] design, implementation, or walkthrough
      # @param languages [Array<String>] optional implementation language slugs
      # @param all_languages [Boolean] include all recognized language policies when phase is implementation
      # @return [Array<String>] resolved paths of active policy files (empty if unconfigured or unreadable)
      def loaded_paths(phase, *languages, all_languages: false)
        root = policy_directory
        return [] unless root && File.directory?(root)

        select_paths(root, phase, languages, all_languages: all_languages)
      rescue ArtifactError, SystemCallError
        []
      end

      # @param max_bytes [Integer] byte limit per file preview
      # @return [Array<Hash>] recognized policy paths and (possibly truncated) UTF-8 contents
      def existing_policies(max_bytes: PREVIEW_MAX_BYTES)
        root = policy_directory
        return [] unless root && File.directory?(root)

        files, = scan_policies(root, true)
        files.filter_map { |path| preview_policy(path, max_bytes) }
      rescue ArtifactError, SystemCallError
        []
      end

      # @return [String, nil] configured policies directory, if any
      def policy_directory
        config = configuration
        File.join(config.fetch('directory'), 'policies') if config['configured']
      end

      private

      def validate_selection!(phase, languages)
        return if NON_LANGUAGE_PHASES.include?(phase) && languages.empty?
        return if phase == 'implementation' && languages.all? { |id| LANGUAGE.match?(id) && !PHASES.include?(id) }

        raise ArtifactError, 'Use personal-policy design, walkthrough, or implementation [LANGUAGE ...]. ' \
                             'Use lowercase language names such as ruby or c-sharp.'
      end

      def scan_policies(directory, configured)
        return [[], [], []] unless configured
        raise Errno::ENOENT, directory unless File.directory?(directory)

        all = Dir.glob('**/*.md', base: directory).sort.reject { |rel| hidden_path?(rel) }
                 .map { |rel| [rel, File.join(directory, rel)] }
        recognized = []
        ignored = []
        all.each do |rel, path|
          classified_phase(rel) ? recognized << path : ignored << path
        end
        [recognized, ignored, []]
      rescue SystemCallError => e
        [[], [], [e.message]]
      end

      def select_paths(root, phase, languages, all_languages: false)
        validate_selection!(phase, languages)
        candidates = phase_paths(root, phase)
        if phase == 'implementation'
          langs = languages.empty? && all_languages ? discovered_languages(root) : languages.uniq
          langs.each { |lang| candidates.concat(language_paths(root, lang)) }
        end
        dedupe_existing(candidates)
      end

      def phase_paths(root, phase)
        [File.join(root, "#{phase}.md"), *sorted_dir_markdown(File.join(root, phase))]
      end

      def language_paths(root, lang)
        prefixed = Dir.glob("#{lang}[-_]*.md", base: root).sort
                      .grep(LANG_PREFIXED)
                      .map { |name| File.join(root, name) }
        [File.join(root, "#{lang}.md"), *prefixed, *sorted_dir_markdown(File.join(root, 'implementation', lang))]
      end

      def sorted_dir_markdown(dir)
        return [] unless File.directory?(dir)

        Dir.children(dir).sort.filter_map do |name|
          File.join(dir, name) if SUBDIR_FILE.match?(name) && File.file?(File.join(dir, name))
        end
      end

      def discovered_languages(root)
        return [] unless File.directory?(root)

        top = Dir.children(root).filter_map { |name| extract_language_slug(name) }
        nested_dir = File.join(root, 'implementation')
        nested = if File.directory?(nested_dir)
                   Dir.children(nested_dir).select do |name|
                     LANGUAGE.match?(name) && !PHASES.include?(name) && File.directory?(File.join(nested_dir, name))
                   end
                 else
                   []
                 end
        (top + nested).uniq.sort
      end

      def extract_language_slug(name)
        return unless name.end_with?('.md')

        base = File.basename(name, '.md')
        return base if LANGUAGE.match?(base) && !PHASES.include?(base)

        match = LANG_PREFIXED.match(name)
        match[1] if match && !PHASES.include?(match[1])
      end

      def dedupe_existing(paths)
        seen = {}
        paths.each_with_object([]) do |path, result|
          next unless File.exist?(path) || File.symlink?(path)

          resolved = File.file?(path) ? File.realpath(path) : path
          next if seen[resolved]

          seen[resolved] = true
          result << path
        end
      end

      def read_selected_for_report(paths, errors)
        paths.filter_map do |path|
          read_policy(path)
        rescue ArtifactError, SystemCallError => e
          errors << e.message
          nil
        end
      end

      def applicability(directory, files)
        base = Pathname.new(directory)
        phases = { 'design' => [], 'implementation' => [], 'walkthrough' => [] }
        files.each do |path|
          rel = Pathname.new(path).relative_path_from(base).to_s
          phases.fetch(classified_phase(rel) || 'implementation') << path
        end
        phases
      end

      def classified_phase(relative)
        parts = relative.split('/')
        return top_level_phase(parts.first) if parts.one?
        return parts.first if parts.size == 2 && PHASES.include?(parts.first) && SUBDIR_FILE.match?(parts.last)

        return unless parts.size == 3 && parts.first == 'implementation' &&
                      LANGUAGE.match?(parts[1]) && !PHASES.include?(parts[1]) && SUBDIR_FILE.match?(parts.last)

        'implementation'
      end

      def top_level_phase(filename)
        return unless filename.end_with?('.md')

        base = File.basename(filename, '.md')
        return base if PHASES.include?(base)
        return 'implementation' if LANGUAGE.match?(base)

        match = LANG_PREFIXED.match(filename)
        'implementation' if match && !PHASES.include?(match[1])
      end

      def hidden_path?(relative)
        relative.split('/').any? { |segment| segment.start_with?('.') }
      end

      def read_policy(path)
        raise ArtifactError, "#{path}: expected a readable Markdown file" unless File.file?(path)

        content = File.binread(path).force_encoding(Encoding::UTF_8)
        raise ArtifactError, "#{path}: expected valid UTF-8" unless content.valid_encoding?

        { 'path' => path, 'content' => content }
      end

      def preview_policy(path, max_bytes)
        entry = read_policy(path)
        text = entry.fetch('content')
        return entry.merge('truncated' => false) if text.bytesize <= max_bytes

        clipped = text.byteslice(0, max_bytes)
        clipped = clipped.chop until clipped.valid_encoding? || clipped.empty?
        entry.merge('content' => clipped, 'truncated' => true)
      rescue ArtifactError, SystemCallError
        nil
      end
    end
  end
end
