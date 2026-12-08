# frozen_string_literal: true

require_relative 'artifact_error'

module ComprehensionWorkflow
  # Selects developer-owned Markdown for one authoring phase.
  class PersonalPolicy
    LANGUAGE = /\A[a-z][a-z0-9]*(?:-[a-z0-9]+)*\z/
    PHASES = %w[design implementation walkthrough].freeze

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
    # @return [Hash] read-only configuration, applicable files, and read errors
    def report(phase = nil, *languages)
      names = policy_names(phase, languages) if phase
      config = configuration
      directory = File.join(config.fetch('directory'), 'policies')
      files, errors = listed_files(directory, config.fetch('configured'))
      rules = checked_rules(files, names, errors)
      config.merge('files' => files, 'applies_to' => applicability(files), 'rules' => rules, 'errors' => errors)
    end

    # @param phase [String] design, implementation or walkthrough
    # @param languages [Array<String>] implementation language slugs
    # @return [Array<Hash>] absolute paths and UTF-8 contents of applicable files
    # @raise [ArtifactError] if the selection or configured package cannot be read
    def read(phase = nil, *languages)
      names = policy_names(phase, languages)
      root = policy_directory
      return [] unless root

      available = Dir.children(root)
      names.filter_map do |name|
        file = "#{name}.md"
        read_policy(File.join(root, file)) if available.include?(file)
      end
    rescue SystemCallError, ArgumentError, EncodingError => e
      source = @directory ? 'CW_PERSONAL_POLICY_DIR' : 'Personal Policy'
      raise ArtifactError, "#{source}: #{e.message}"
    end

    # @return [String, nil] configured policies directory, if any
    def policy_directory
      config = configuration
      File.join(config.fetch('directory'), 'policies') if config['configured']
    end

    private

    def listed_files(directory, configured)
      return [[], []] unless configured

      files = Dir.children(directory).grep(/\.md\z/).sort.filter_map do |file|
        File.join(directory, file) if LANGUAGE.match?(File.basename(file, '.md'))
      end
      [files, []]
    rescue SystemCallError => e
      [[], [e.message]]
    end

    def checked_rules(files, names, errors)
      paths = files.to_h { |path| [File.basename(path, '.md'), path] }
      (names || paths.keys).filter_map do |name|
        path = paths[name]
        content = read_policy(path) if path
        content if names
      rescue ArtifactError, SystemCallError => e
        errors << e.message
        nil
      end
    end

    def applicability(files)
      phases = { 'design' => [], 'implementation' => [], 'walkthrough' => [] }
      files.each do |path|
        phase = File.basename(path, '.md')
        phases.fetch(PHASES.include?(phase) ? phase : 'implementation') << path
      end
      phases
    end

    def policy_names(phase, languages)
      return [phase] if %w[design walkthrough].include?(phase) && languages.empty?

      unless phase == 'implementation' && languages.all? { |id| LANGUAGE.match?(id) && !PHASES.include?(id) }
        raise ArtifactError, 'Use personal-policy design, walkthrough, or implementation [LANGUAGE ...]. ' \
                             'Use lowercase language names such as ruby or c-sharp.'
      end

      ['implementation', *languages.uniq]
    end

    def read_policy(path)
      raise ArtifactError, "#{path}: expected a readable Markdown file" unless File.file?(path)

      content = File.binread(path).force_encoding(Encoding::UTF_8)
      raise ArtifactError, "#{path}: expected valid UTF-8" unless content.valid_encoding?

      { 'path' => path, 'content' => content }
    end
  end
end
