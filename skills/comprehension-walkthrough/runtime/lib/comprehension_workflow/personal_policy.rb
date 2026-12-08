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
      raise ArtifactError, "CW_PERSONAL_POLICY_DIR: #{e.message}"
    end

    # @return [String, nil] configured policies directory, if any
    def policy_directory
      return if @directory.nil?

      raise ArtifactError, 'CW_PERSONAL_POLICY_DIR is empty. Set a directory or unset it for defaults.' if
        @directory.strip.empty?

      File.join(File.expand_path(@directory, @project), 'policies')
    end

    private

    def policy_names(phase, languages)
      return [phase] if %w[design walkthrough].include?(phase) && languages.empty?

      unless phase == 'implementation' && languages.all? { |id| LANGUAGE.match?(id) && !PHASES.include?(id) }
        raise ArtifactError, 'Use personal-policy design, walkthrough, or implementation [LANGUAGE ...]. ' \
                             'Use lowercase language names such as ruby or c-sharp.'
      end

      ['implementation', *languages.uniq]
    end

    def read_policy(path)
      raise ArtifactError, "CW_PERSONAL_POLICY_DIR: #{path}: expected a readable Markdown file" unless File.file?(path)

      content = File.binread(path).force_encoding(Encoding::UTF_8)
      raise ArtifactError, "CW_PERSONAL_POLICY_DIR: #{path}: expected valid UTF-8" unless content.valid_encoding?

      { 'path' => path, 'content' => content }
    end
  end
end
