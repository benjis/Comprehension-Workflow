# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'find'
require 'json'
require 'open3'
require 'pathname'
require 'rbconfig'
require 'time'
require 'tmpdir'
require_relative '../lib/comprehension_workflow/package_version'

module ComprehensionWorkflow
  # Packages the workflow for the user's local Skill directory.
  class LocalRelease
    NAME = 'comprehension-workflow'
    PHASES = %w[workflow design design-review requirements test-preparation verification].freeze
    CORE = '.release/bin/comprehension-artifacts-core'
    LAUNCHER = '.release/bin/comprehension-artifacts'
    ENTRY = <<~MARKDOWN

      # Implementation Workflow

      Read the [packaged workflow entry](.release/.agents/skills/comprehension-workflow/SKILL.md) and follow its links to the guide, phase instructions, and templates. Resolve the files within this installation.

      Use the [installed Artifact CLI](.release/bin/comprehension-artifacts) for the guide's CLI commands. Run it with Ruby and pass the target project explicitly with `--project` and the slice ID with `--slice`. Treat the installed Skill and development source as read-only. Save workflow artifacts in the target project.
    MARKDOWN

    # @param source [String] absolute path to the development checkout
    # @return [String] version of the local release
    def self.version(source) = PackageVersion.read(source)

    # @param source [String] absolute path to the development checkout
    # @param agent_home [String] directory that contains the user's skills directory
    def initialize(source, agent_home)
      @source = source
      @home = resolved_path(agent_home)
      @skills = File.join(@home, 'skills')
      @destination = File.join(@skills, NAME)
      @version = self.class.version(source)
    end

    # @return [Hash] installed version, Skill path, CLI path, and optional backup
    def install
      ensure_safe_destination
      FileUtils.mkdir_p(@skills)
      File.open(File.join(@home, '.comprehension-workflow-release.lock'), File::RDWR | File::CREAT, 0o600) do |lock|
        lock.flock(File::LOCK_EX)
        check_existing_installation
        staged_install
      end
    end

    private

    def resolved_path(path)
      absolute = Pathname.new(File.expand_path(path))
      existing = absolute.ascend.find(&:exist?)
      File.expand_path(absolute.relative_path_from(existing), File.realpath(existing))
    end

    def ensure_safe_destination
      if @home == @source || @home.start_with?("#{@source}/")
        raise ArgumentError, 'The agent home must be outside the development checkout'
      end
      raise ArgumentError, 'The skills directory must be a real directory' if File.symlink?(@skills)
    end

    def check_existing_installation
      return unless File.exist?(@destination) || File.symlink?(@destination)

      manifest = File.join(@destination, 'RELEASE.json')
      if File.symlink?(@destination) || !File.directory?(@destination) || !File.file?(manifest) ||
         JSON.parse(File.read(manifest))['skill'] != NAME
        raise ArgumentError, "Refusing to replace an unrecognized installation: #{@destination}"
      end
    end

    def staged_install
      Dir.mktmpdir('.comprehension-workflow-release-', @home) do |work|
        stage = File.join(work, NAME)
        build(stage)
        verify_runtime(stage)
        seal_payload(stage)
        backup = publish(stage)
        { version: @version, skill: File.join(@destination, 'SKILL.md'),
          cli: File.join(@destination, LAUNCHER), backup: backup }
      ensure
        make_directories_writable(stage) if File.directory?(stage)
      end
    end

    def build(stage)
      copied = payload_paths.to_h do |path|
        relative = path == 'bin/comprehension-artifacts' ? CORE : ".release/#{path}"
        copy_file(path, File.join(stage, relative))
        [path, relative]
      end
      create_entry(stage)
      copy_file('scripts/artifact_launcher.rb', File.join(stage, LAUNCHER))
      File.write(File.join(stage, 'RELEASE.json'), "#{JSON.pretty_generate(manifest(copied))}\n")
      write_checksums(stage)
    end

    def payload_paths
      skills = PHASES.flat_map do |phase|
        directory = ".agents/skills/comprehension-#{phase}"
        mandatory = File.join(directory, 'SKILL.md')
        raise ArgumentError, "Missing #{mandatory}" unless File.file?(File.join(@source, mandatory))

        files_under(directory)
      end
      skills + files_under('lib/comprehension_workflow') + files_under('templates') +
        %w[bin/comprehension-artifacts config/comprehension-policy.yml config/comprehension-policy-examples.yml
           VERSION CHANGELOG.md]
    end

    def files_under(directory)
      Dir.glob("#{directory}/**/*", base: @source).select { |path| File.file?(File.join(@source, path)) }
    end

    def copy_file(relative, destination)
      source = File.join(@source, relative)
      unless !File.symlink?(source) && File.realpath(source).start_with?("#{@source}/")
        raise ArgumentError, "Release file must be inside the development checkout: #{relative}"
      end

      FileUtils.mkdir_p(File.dirname(destination))
      FileUtils.cp(source, destination)
    end

    def create_entry(stage)
      source_entry = File.read(File.join(stage, ".release/.agents/skills/#{NAME}/SKILL.md"))
      header = source_entry[/\A---\n.*?\n---\n/m]
      raise ArgumentError, 'The workflow Skill is missing its metadata header' unless header

      File.write(File.join(stage, 'SKILL.md'), header + ENTRY)
    end

    def manifest(copied)
      { skill: NAME, version: @version, installed_at: Time.now.utc.iso8601,
        development_source: @source, copied_payload: copied }
    end

    def write_checksums(stage)
      sums = Dir.glob('**/*', File::FNM_DOTMATCH, base: stage).sort.filter_map do |relative|
        path = File.join(stage, relative)
        "#{Digest::SHA256.file(path).hexdigest}  #{relative}\n" if File.file?(path)
      end
      File.write(File.join(stage, 'SHA256SUMS'), sums.join)
    end

    def verify_runtime(stage)
      output, status = Open3.capture2e(RbConfig.ruby, File.join(stage, LAUNCHER), '--version', chdir: stage)
      return if status.success? && output.strip == @version

      raise ArgumentError, "Packaged Artifact CLI could not confirm version #{@version}:\n#{output}"
    end

    def seal_payload(stage)
      # Keep the top-level staging directory writable until it has been moved into place.
      Find.find(stage) do |path|
        next if path == stage

        executable = [CORE, LAUNCHER].include?(path.delete_prefix("#{stage}/"))
        mode = File.directory?(path) || executable ? 0o555 : 0o444
        File.chmod(mode, path)
      end
    end

    def publish(stage)
      backup, mode = backup_details
      move_directory(@destination, backup, mode) if backup
      installed = false
      File.rename(stage, @destination)
      installed = true
      File.chmod(0o555, @destination)
      backup
    rescue SystemCallError
      File.rename(@destination, stage) if installed
      move_directory(backup, @destination, mode) if backup && File.exist?(backup)
      raise
    end

    def backup_details
      return [] unless File.exist?(@destination)

      backups = File.join(@home, 'comprehension-workflow-backups')
      FileUtils.mkdir_p(backups, mode: 0o700)
      backup = File.join(Dir.mktmpdir('release-', backups), NAME)
      [backup, File.stat(@destination).mode & 0o777]
    end

    def move_directory(source, target, mode)
      # Renaming a directory across parents can require write permission on the directory itself.
      File.chmod(mode | 0o200, source)
      File.rename(source, target)
    ensure
      File.chmod(mode, File.exist?(target) ? target : source) if mode
    end

    def make_directories_writable(stage)
      Find.find(stage) { |path| File.chmod(0o755, path) if File.directory?(path) }
    end
  end
end
