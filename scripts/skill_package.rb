# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'tmpdir'

module ComprehensionWorkflow
  # Validates and packages the single-source cw Skill directory.
  class SkillPackage
    NAME = 'cw'
    DIRECTORY = "skills/#{NAME}".freeze
    LAUNCHER = 'runtime/bin/comprehension-artifacts'
    CHECKSUMS = 'SHA256SUMS'
    SYNCED_FILES = {
      'VERSION' => 'runtime/VERSION',
      'CHANGELOG.md' => 'CHANGELOG.md'
    }.freeze

    # @param source [String] absolute development checkout path
    def initialize(source)
      @source = source
    end

    # @param destination [String] fresh directory in which to build the Skill
    # @return [void]
    def build(destination)
      package_root = File.join(@source, DIRECTORY)
      copy_package(package_root, destination)
      sync_metadata(destination)
      write_checksums(destination)
    end

    # @param check [Boolean] compare the committed package instead of updating metadata/checksums
    # @return [String] path to the public package
    def publish(check:)
      destination = File.join(@source, DIRECTORY)
      Dir.mktmpdir('comprehension-skill-package-') do |directory|
        stage = File.join(directory, File.basename(destination))
        build(stage)
        if check
          verify_matches(stage, destination)
        else
          update_metadata(stage, destination)
        end
      end
      destination
    end

    private

    def copy_package(package_root, destination)
      if File.symlink?(package_root) || !File.directory?(package_root)
        raise ArgumentError, "Missing or invalid Skill directory: #{DIRECTORY}"
      end

      files_under(package_root, '.').each do |relative|
        next if relative == CHECKSUMS

        input = File.join(package_root, relative)
        if File.symlink?(input) || !File.realpath(input).start_with?("#{@source}/")
          raise ArgumentError, "Release file must be inside the development checkout: #{DIRECTORY}/#{relative}"
        end

        output = File.join(destination, relative)
        FileUtils.mkdir_p(File.dirname(output))
        FileUtils.cp(input, output)
      end
    end

    def sync_metadata(destination)
      SYNCED_FILES.each do |source_name, target_relative|
        input = File.join(@source, source_name)
        next unless File.file?(input)

        output = File.join(destination, target_relative)
        FileUtils.mkdir_p(File.dirname(output))
        FileUtils.cp(input, output)
      end
    end

    def update_metadata(stage, destination)
      [*SYNCED_FILES.values, CHECKSUMS].each do |relative|
        source_file = File.join(stage, relative)
        next unless File.file?(source_file)

        target_file = File.join(destination, relative)
        FileUtils.mkdir_p(File.dirname(target_file))
        FileUtils.cp(source_file, target_file)
      end
    end

    def files_under(root, directory)
      Dir.glob("#{directory}/**/*", File::FNM_DOTMATCH, base: root).filter_map do |path|
        relative = path.delete_prefix('./')
        next if File.basename(relative) == '.DS_Store'

        full = File.join(root, relative)
        relative if File.file?(full) || File.symlink?(full)
      end
    end

    def write_checksums(stage)
      sums = files_under(stage, '.').sort.map do |path|
        "#{Digest::SHA256.file(File.join(stage, path)).hexdigest}  #{path}\n"
      end
      File.write(File.join(stage, CHECKSUMS), sums.join)
    end

    def verify_matches(stage, destination)
      expected = files_under(stage, '.').sort
      actual_files = files_under(destination, '.').sort
      matches = expected.all? do |path|
        actual = File.join(destination, path)
        !File.symlink?(actual) && FileUtils.compare_file(File.join(stage, path), actual)
      end
      return if !File.symlink?(destination) && expected == actual_files && matches

      raise ArgumentError, 'The public Skill package is out of date. Run ruby bin/release --build.'
    end
  end
end
