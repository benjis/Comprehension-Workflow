# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'pathname'
require 'tmpdir'
module ComprehensionWorkflow
  # Builds the portable CW package for Skills CLI.
  class SkillPackage
    NAME = 'cw'
    DIRECTORY = "skills/#{NAME}".freeze
    LAUNCHER = 'runtime/bin/comprehension-artifacts'
    CHECKSUMS = 'SHA256SUMS'

    # @param source [String] absolute development checkout path
    def initialize(source)
      @source = source
    end

    # @param destination [String] fresh directory in which to build the Skill
    # @return [void]
    def build(destination)
      paths = payload_paths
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
    # @return [String] path to the public package
    def publish(check:)
      destination = File.join(@source, DIRECTORY)
      Dir.mktmpdir('comprehension-skill-package-') do |directory|
        stage = File.join(directory, File.basename(destination))
        build(stage)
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
      paths = files_under(@source, 'skill/references').to_h { |path| [path, path.delete_prefix('skill/')] }
      paths['skill/cw.md'] = 'SKILL.md'
      files_under(@source, 'templates').each { |path| paths[path] = path.sub('templates/', 'assets/') }
      paths.merge(runtime_paths)
    end

    def runtime_paths
      legacy = 'lib/comprehension_workflow/design/legacy_web_review/'
      paths = files_under(@source, 'lib/comprehension_workflow')
              .reject { |path| path.start_with?(legacy) } + ['VERSION']
      paths.to_h { |path| [path, "runtime/#{path}"] }.merge(
        'CHANGELOG.md' => 'CHANGELOG.md', 'bin/comprehension-artifacts' => LAUNCHER
      )
    end

    def files_under(root, directory)
      Dir.glob("#{directory}/**/*", File::FNM_DOTMATCH, base: root).select do |path|
        File.file?(File.join(root, path)) || File.symlink?(File.join(root, path))
      end
    end

    def write_instructions(input, output, relative, paths)
      content = File.read(input)
      content = content.sub('/path/to/comprehension-workflow/bin/comprehension-artifacts',
                            %("/absolute/path/to/installed/#{NAME}/#{LAUNCHER}"))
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
