# frozen_string_literal: true

require 'open3'
require 'rbconfig'
require 'rubygems/package'
require 'stringio'
require_relative 'release_notes'
require_relative 'release_publication'
require_relative 'skill_package'

module ComprehensionWorkflow
  # Runs release commands from a known checkout and stops on failures.
  class ReleaseCommands
    # @param root [String] repository root
    def initialize(root)
      @root = root
    end

    # @param args [Array<String>] executable and arguments
    # @param env [Hash] environment overrides
    # @param directory [String] command working directory
    # @return [String] command stdout
    def run(*args, env: {}, directory: @root)
      output, error, status = Open3.capture3(env, *args, chdir: directory)
      return output if status.success?

      raise ArgumentError, "#{args.first} #{args[1]} failed (#{status.exitstatus})\n#{error}#{output}".rstrip
    end

    # @param args [Array<String>] Git arguments
    # @return [String] Git stdout
    def git(*) = run('git', *)
  end

  # Prepares and validates releases without changing the packaging implementation.
  class ReleaseManagement
    VERSION = /\A(?:0|[1-9]\d*)\.(?:0|[1-9]\d*)\.(?:0|[1-9]\d*)\z/
    CHANGELOG = 'CHANGELOG.md'
    PACKAGES = SkillPackage::DIRECTORIES

    # @param root [String] repository root
    def initialize(root)
      @root = root
      @commands = ReleaseCommands.new(root)
    end

    # @param version [String] target stable SemVer version
    # @param notes [String, nil] path to reviewed Markdown release notes
    # @return [String] preparation status
    def prepare(version, notes: nil)
      validate_version(version)
      branch
      reject_existing_tag(version)
      changes = dirty_paths
      current = read('VERSION').strip
      committed = git('show', 'HEAD:VERSION').strip
      validate_preparation(version, current, committed, changes)
      supplied = File.read(notes) if notes
      changelog = ReleaseNotes.new(read(CHANGELOG), version).prepare(supplied)
      if committed != version
        File.write(File.join(@root, 'VERSION'), "#{version}\n")
        File.write(File.join(@root, CHANGELOG), changelog)
        @commands.run(RbConfig.ruby, 'bin/release', '--build')
      end
      validate_checks
      "Prepared v#{version}. Review and commit VERSION, CHANGELOG.md, and #{PACKAGES.join(' and ')} before publishing."
    end

    # @param version [String] prepared stable SemVer version
    # @param remote [String] explicitly selected Git remote
    # @param repo [String] explicitly selected GitHub owner/repository
    # @return [String] verified GitHub Release URL
    def publish(version, remote:, repo:)
      validate_version(version)
      release_branch, commit = release_commit(version)
      notes = ReleaseNotes.new(git('show', "#{commit}:#{CHANGELOG}"), version).body
      publication = ReleasePublication.new(@commands, version, remote, repo)
      publication.check_destination(release_branch)
      validate_checks
      unless release_commit(version) == [release_branch, commit]
        raise ArgumentError, 'The release branch or commit changed during validation'
      end

      verify_committed_package(commit)
      publication.publish(release_branch, commit, notes)
    end

    private

    def git(...) = @commands.git(...)
    def read(path) = File.read(File.join(@root, path))

    def branch
      git('symbolic-ref', '--short', 'HEAD').strip
    rescue ArgumentError
      raise ArgumentError, 'Check out the release branch before preparing or publishing'
    end

    def dirty_paths
      status = git('status', '--porcelain=v1', '-z', '--untracked-files=all', '--no-renames')
      status.split("\0").map { |path| path[3..] }
    end

    def validate_version(version)
      return if VERSION.match?(version)

      raise ArgumentError, 'Use a stable SemVer version such as 1.2.3, without the v prefix'
    end

    def validate_bump(version, previous)
      validate_version(previous)
      return if (version.split('.').map(&:to_i) <=> previous.split('.').map(&:to_i)).positive?

      raise ArgumentError, "Target #{version} must be newer than #{previous}"
    end

    def reject_existing_tag(version)
      tags = git('tag', '--list', 'v*').lines.map { |tag| tag.strip.delete_prefix('v') }
      raise ArgumentError, "Tag v#{version} already exists" if tags.include?(version)

      tags.grep(VERSION).each { |tag| validate_bump(version, tag) }
    end

    def validate_preparation(version, current, committed, changes)
      if committed == version
        release_commit(version)
        return
      end

      validate_bump(version, committed)
      return if changes.empty? && current == committed
      return if current == version && changes.all? { |path| release_path?(path) }

      raise ArgumentError, 'Prepare from a clean tree or resume with only this version’s release files changed'
    end

    def release_path?(path)
      %w[VERSION CHANGELOG.md].include?(path) || PACKAGES.any? { |directory| path.start_with?("#{directory}/") }
    end

    def release_commit(version)
      raise ArgumentError, 'Publish from a clean working tree' unless dirty_paths.empty?
      raise ArgumentError, "VERSION must match #{version}" unless read('VERSION').strip == version

      commit, parent = git('rev-list', '--parents', '-n', '1', 'HEAD').split
      raise ArgumentError, 'The target must be newer than the version in an existing parent commit' unless parent

      validate_bump(version, git('show', "#{parent}:VERSION").strip)
      changes = git('diff', '--name-only', '--no-renames', '-z', parent, commit).split("\0")
      unless changes.all? { |path| release_path?(path) }
        raise ArgumentError, 'The release commit contains changes outside VERSION, CHANGELOG.md, and the package'
      end

      [branch, commit]
    end

    def validate_checks
      @commands.run(RbConfig.ruby, 'bin/release', '--check')
      @commands.run('bundle', 'exec', 'rspec', env: { 'CW_SKILLS_CLI_TEST' => '1' })
      @commands.run('bundle', 'exec', 'rubocop')
    end

    def verify_committed_package(commit)
      archive = git('archive', '--format=tar', commit, *PACKAGES)
      committed = Gem::Package::TarReader.new(StringIO.new(archive)).each_with_object({}) do |entry, files|
        files[entry.full_name] = entry.read if entry.file?
      end
      patterns = PACKAGES.map { |directory| "#{directory}/**/*" }
      current = Dir.glob(patterns, File::FNM_DOTMATCH, base: @root).filter_map do |path|
        file = File.join(@root, path)
        [path, File.binread(file)] if File.file?(file)
      end.to_h
      return if committed == current && !current.empty?

      raise ArgumentError, 'The verified Skill package must match the files in the release commit'
    end
  end
end
