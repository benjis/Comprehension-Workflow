# frozen_string_literal: true

require_relative 'development_bundle'

module ComprehensionWorkflow
  # Owns the project-local cw-dev slot and leaves other Skills to their installers.
  class DevelopmentInstallation
    # @param operation [Symbol] install or uninstall
    # @param args [Array<String>] command-line project path
    # @param source [String] path to the CW checkout
    # @return [Integer] command exit status
    def self.run(operation, args, source:)
      usage = "Usage: bin/dev-#{operation} <target-project-path>"
      if [%w[--help], %w[-h]].include?(args)
        puts usage
        return 0
      end

      raise ArgumentError, usage unless args.one?

      installation = new(args.first)
      operation == :install ? installation.install(source) : installation.uninstall
      0
    rescue ArgumentError, KeyError, SystemCallError => e
      warn e.message
      1
    end

    # @param project [String] existing target project directory
    def initialize(project)
      @project = File.realpath(project)
      home = File.realpath(Dir.home)
      global_skills = File.join(home, '.agents')
      global_skills = File.realpath(global_skills) if File.exist?(global_skills)
      if @project == home || @project == global_skills || @project.start_with?("#{global_skills}/")
        raise ArgumentError, 'Choose a project outside the user-wide Skills directory'
      end
      raise ArgumentError, 'The target project must be a directory' unless File.directory?(@project)

      @agents = File.join(@project, '.agents')
      @skills = File.join(@agents, 'skills')
      @destination = File.join(@skills, DevelopmentBundle::NAME)
    end

    # @param source [String] path to the CW checkout
    # @return [void]
    def install(source)
      metadata = with_project_lock do
        check_directory(@agents, create: true)
        check_directory(@skills, create: true)
        installed?
        stage_installation(source)
      end
      report(metadata)
    end

    # @return [void]
    def uninstall
      removed = with_project_lock do
        next false unless check_directory(@agents) && check_directory(@skills) && installed?

        Dir.mktmpdir('.cw-dev-', @agents) do |stage|
          File.rename(@destination, File.join(stage, DevelopmentBundle::NAME))
        end
        true
      end
      puts removed ? "Removed #{@destination}" : "No cw-dev installation at #{@destination}"
    end

    private

    def with_project_lock
      File.open(@project, File::RDONLY | File::NOFOLLOW) do |directory|
        raise ArgumentError, "Could not lock project #{@project}" unless directory.flock(File::LOCK_EX)

        yield
      end
    end

    def check_directory(path, create: false)
      Dir.mkdir(path) if create && !File.exist?(path) && !File.symlink?(path)
      raise ArgumentError, "#{path}: expected a real directory" unless File.lstat(path).directory?

      true
    rescue Errno::ENOENT
      false
    end

    def installed?
      return false unless check_directory(@destination)

      DevelopmentBundle.verify(@destination)
      true
    end

    def stage_installation(source)
      stage = Dir.mktmpdir('.cw-dev-', @agents)
      candidate = File.join(stage, 'candidate')
      backup = File.join(stage, 'previous')
      metadata = DevelopmentBundle.build(source, candidate)
      updating = installed?
      publish(candidate, backup, updating)
      FileUtils.remove_entry(backup) if updating
      metadata
    ensure
      FileUtils.remove_entry(stage) if stage && !File.exist?(backup)
    end

    def publish(candidate, backup, updating)
      File.rename(@destination, backup) if updating
      File.rename(candidate, @destination)
    rescue SystemCallError, SignalException
      File.rename(backup, @destination) if File.exist?(backup) && !File.exist?(@destination)
      raise
    end

    def report(metadata)
      tree = metadata.fetch('working_tree_dirty') ? 'with local changes' : 'clean'
      branch = metadata['source_branch'] || 'detached HEAD'
      puts "Installed cw-dev for #{@project}\n  #{@destination}",
           "Source #{metadata.fetch('source_commit')} (#{branch}, #{tree})",
           "Content SHA-256 #{metadata.fetch('content_sha256')}",
           'Start a fresh session and select $cw-dev in Codex or @cw-dev in OpenCode.'
    end
  end
end
