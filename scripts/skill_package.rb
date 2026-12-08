# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'pathname'
require 'tmpdir'
require_relative '../lib/comprehension_workflow/package_version'

module ComprehensionWorkflow
  # Builds the same portable package for Skills CLI and for the local installer.
  class SkillPackage
    NAME = 'comprehension-workflow'
    DIRECTORY = "skills/#{NAME}".freeze
    WALKTHROUGH_NAME = 'comprehension-walkthrough'
    WALKTHROUGH_DIRECTORY = "skills/#{WALKTHROUGH_NAME}".freeze
    DIRECTORIES = [DIRECTORY, WALKTHROUGH_DIRECTORY].freeze
    LAUNCHER = 'runtime/bin/comprehension-artifacts'
    CORE = "#{LAUNCHER}-core".freeze
    POLICY_LAUNCHER = 'runtime/bin/comprehension-personal-policy'
    PHASES = %w[workflow design design-review requirements test-preparation verification walkthrough].freeze
    ENTRY = ".agents/skills/#{NAME}/SKILL.md".freeze
    WALKTHROUGH_ENTRY = ".agents/skills/#{WALKTHROUGH_NAME}/SKILL.md".freeze
    GUIDE = "references/#{NAME}/references/implementation-workflow.md".freeze
    POLICY_GUIDE = ".agents/skills/#{NAME}/references/personal-comprehension-policy.md".freeze
    POLICY_RUNTIME = %w[artifact_error artifact_store personal_policy personal_policy_command record_fields
                        source_identity unique_json_object].freeze
    CHECKSUMS = 'SHA256SUMS'

    # @param source [String] absolute development checkout path
    def initialize(source)
      @source = source
    end

    # @param destination [String] fresh directory in which to build the Skill
    # @param walkthrough [Boolean] build the independently installable Walkthrough Skill
    # @return [void]
    def build(destination, walkthrough: false)
      paths = walkthrough ? walkthrough_paths : payload_paths
      paths.each do |source, relative|
        input = File.join(@source, source)
        if File.symlink?(input) || !File.realpath(input).start_with?("#{@source}/")
          raise ArgumentError, "Release file must be inside the development checkout: #{source}"
        end

        output = File.join(destination, relative)
        FileUtils.mkdir_p(File.dirname(output))
        if source.end_with?('.md')
          write_instructions(input, output, relative, paths)
        else
          FileUtils.cp(input, output)
        end
      end
      write_checksums(destination)
    end

    # @param check [Boolean] compare the committed package instead of rebuilding it
    # @param walkthrough [Boolean] select the standalone Walkthrough package
    # @return [String] path to the public package
    def publish(check:, walkthrough: false)
      destination = File.join(@source, walkthrough ? WALKTHROUGH_DIRECTORY : DIRECTORY)
      Dir.mktmpdir('comprehension-skill-package-') do |directory|
        stage = File.join(directory, File.basename(destination))
        build(stage, walkthrough:)
        if check
          verify_matches(stage, destination)
        else
          replace_generated_package(stage, destination)
        end
      end
      destination
    end

    private

    def payload_paths
      paths = PHASES.flat_map { |phase| phase_paths(phase) }.to_h
      files_under(@source, 'templates').each { |path| paths[path] = path.sub('templates/', 'assets/') }
      paths.merge(runtime_paths)
    end

    def walkthrough_paths
      paths = phase_paths('walkthrough').to_h.transform_values do |path|
        path.delete_prefix("references/#{WALKTHROUGH_NAME}/")
      end
      paths[WALKTHROUGH_ENTRY] = 'SKILL.md'
      paths[POLICY_GUIDE] = 'references/personal-comprehension-policy.md'
      POLICY_RUNTIME.each do |name|
        file = "lib/comprehension_workflow/#{name}.rb"
        paths[file] = "runtime/#{file}"
      end
      paths.merge('bin/comprehension-personal-policy' => POLICY_LAUNCHER)
    end

    def phase_paths(phase)
      directory = ".agents/skills/comprehension-#{phase}"
      raise ArgumentError, "Missing #{directory}/SKILL.md" unless File.file?(File.join(@source, directory, 'SKILL.md'))

      files_under(@source, directory).map do |path|
        relative = path.sub('.agents/skills/', 'references/').sub(%r{/SKILL\.md\z}, '/phase.md')
        [path, path == ENTRY ? 'SKILL.md' : relative]
      end
    end

    def runtime_paths
      paths = files_under(@source, 'lib/comprehension_workflow') +
              %w[VERSION config/comprehension-policy.yml config/comprehension-policy-examples.yml]
      paths.to_h { |path| [path, "runtime/#{path}"] }.merge(
        'CHANGELOG.md' => 'CHANGELOG.md', 'bin/comprehension-artifacts' => CORE,
        'scripts/artifact_launcher.rb' => LAUNCHER, 'bin/comprehension-personal-policy' => POLICY_LAUNCHER
      )
    end

    def files_under(root, directory)
      Dir.glob("#{directory}/**/*", File::FNM_DOTMATCH, base: root).select do |path|
        File.file?(File.join(root, path)) || File.symlink?(File.join(root, path))
      end
    end

    def write_instructions(input, output, relative, paths)
      content = File.read(input)
      content = content.sub(/^metadata:\n  internal: "true"\n/, '') if relative == 'SKILL.md'
      if input.end_with?(ENTRY)
        content << "\nRun the [bundled Artifact CLI](#{LAUNCHER}) with Ruby 3.3. " \
                   'Locate it relative to this Skill entry and pass the target project and slice explicitly. ' \
                   "See the guide for the full command.\n"
      elsif relative.end_with?('/phase.md')
        content = content.sub(/\A---\n.*?\n---\n\n/m, '')
      elsif relative == GUIDE
        content = content.sub('/path/to/comprehension-workflow/bin/comprehension-artifacts',
                              %("/absolute/path/to/installed/#{NAME}/#{LAUNCHER}"))
      end

      source_directory = File.dirname(input)
      File.write(output, content.gsub(%r{\]\((?![a-z]+:|/|#)([^\s)#]+\.md)(#[^)]*)?\)}i) do
        reference = Pathname.new(File.expand_path(Regexp.last_match(1), source_directory))
        fragment = Regexp.last_match(2)
        package_reference = Pathname.new(paths.fetch(reference.relative_path_from(Pathname.new(@source)).to_s))
        "](#{package_reference.relative_path_from(Pathname.new(File.dirname(relative)))}#{fragment})"
      end)
    end

    def write_checksums(stage)
      sums = files_under(stage, '.').sort.map do |path|
        "#{Digest::SHA256.file(File.join(stage, path)).hexdigest}  #{path.delete_prefix('./')}\n"
      end
      File.write(File.join(stage, CHECKSUMS), sums.join)
    end

    def verify_matches(stage, destination)
      expected = files_under(stage, '.')
      matches = expected.all? do |path|
        actual = File.join(destination, path)
        !File.symlink?(actual) && FileUtils.compare_file(File.join(stage, path), actual)
      end
      return if !File.symlink?(destination) && expected == files_under(destination, '.') && matches

      raise ArgumentError, 'The public Skill package is out of date. Run ruby bin/release --build.'
    end

    def replace_generated_package(stage, destination)
      if File.exist?(destination) || File.symlink?(destination)
        if File.symlink?(destination) || !File.file?(File.join(destination, CHECKSUMS))
          raise ArgumentError, "Refusing to replace an unrecognized package: #{destination}"
        end

        FileUtils.remove_entry(destination)
      end
      FileUtils.mkdir_p(File.dirname(destination))
      FileUtils.cp_r(stage, destination)
    end
  end
end
