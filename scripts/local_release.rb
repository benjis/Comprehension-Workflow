# frozen_string_literal: true

require 'fileutils'
require 'find'
require 'json'
require 'open3'
require 'pathname'
require 'rbconfig'
require 'time'
require 'tmpdir'
require_relative 'skill_package'

module ComprehensionWorkflow
  # Packages the workflow for the user's local Skill directory.
  class LocalRelease
    NAME = SkillPackage::NAME
    LAUNCHER = SkillPackage::LAUNCHER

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
      if File.symlink?(@destination) || !File.directory?(@destination) || !File.file?(manifest)
        raise ArgumentError, "Refusing to replace an unrecognized installation: #{@destination}"
      end

      record = JSON.parse(File.read(manifest))
      if record['skill'] == NAME && record.key?('development_source')
        raise ArgumentError, "Legacy installation at #{@destination}. See the README migration steps."
      end
      return if record.values_at('skill', 'installer') == [NAME, 'bin/release']

      raise ArgumentError, "Refusing to replace an unrecognized installation: #{@destination}"
    end

    def staged_install
      Dir.mktmpdir('.comprehension-workflow-release-', @home) do |work|
        stage = File.join(work, NAME)
        SkillPackage.new(@source).build(stage)
        record = { skill: NAME, installer: 'bin/release', version: @version, installed_at: Time.now.utc.iso8601 }
        File.write(File.join(stage, 'RELEASE.json'), "#{JSON.pretty_generate(record)}\n")
        verify_runtime(stage)
        seal_payload(stage)
        backup = publish(stage)
        { version: @version, skill: File.join(@destination, 'SKILL.md'),
          cli: File.join(@destination, LAUNCHER), backup: backup }
      ensure
        make_directories_writable(stage) if File.directory?(stage)
      end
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

        relative = path.delete_prefix("#{stage}/")
        executable = [SkillPackage::CORE, SkillPackage::POLICY_LAUNCHER, LAUNCHER].include?(relative)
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
