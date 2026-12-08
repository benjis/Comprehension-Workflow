# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'json'
require 'rbconfig'
require 'tempfile'
require 'tmpdir'
require_relative 'skill_package'

module ComprehensionWorkflow
  # Publishes validated release commits and handles retries after a partial publication.
  class ReleasePublication
    REPO = %r{\A[\w.-]+/[\w.-]+\z}
    GITHUB_URL = %r{\A(?:https://github\.com/|git@github\.com:|ssh://git@github\.com/)(.+?)(?:\.git)?/?\z}i
    SKILLS_CLI = 'skills@1.9.1'

    # @param commands [ReleaseCommands] command runner rooted in the checkout
    # @param version [String] validated SemVer version
    # @param remote [String] explicitly selected Git remote
    # @param repo [String] explicitly selected GitHub owner/repository
    def initialize(commands, version, remote, repo)
      @commands = commands
      @tag = "v#{version}"
      @tag_ref = "refs/tags/#{@tag}"
      @remote = remote
      @repo = repo
    end

    # @param branch [String] checked-out release branch
    # @return [Hash] checked remote references
    def check_destination(branch)
      unless @remote.match?(/\A\w[\w.-]*\z/) && @repo.match?(REPO)
        raise ArgumentError, 'Specify a Git remote name and a GitHub owner/repository'
      end

      fetch = git('remote', 'get-url', '--all', @remote).lines
      push = git('remote', 'get-url', '--push', '--all', @remote).lines
      unless [fetch, push].all? { |urls| urls.size == 1 && urls.first.strip[GITHUB_URL, 1]&.casecmp?(@repo) }
        raise ArgumentError, "Fetch and push for #{@remote} must both point to github.com/#{@repo}"
      end

      refs = remote_refs(branch)
      return refs if refs['HEAD'] == branch_ref(branch) && refs.key?(branch_ref(branch))

      raise ArgumentError, "Check out #{@remote}'s default branch before publishing"
    end

    # @param branch [String] validated default branch
    # @param commit [String] release commit SHA
    # @param notes [String] checked user-facing Markdown
    # @return [String] verified release URL
    def publish(branch, commit, notes)
      refs = check_destination(branch)
      release = github_release
      check_existing_tag(refs, commit)
      check_existing_release(release, refs, notes) if release
      push_tag_and_branch(branch, commit, refs.fetch(branch_ref(branch))) unless refs.key?(@tag_ref)
      verify_tag_and_branch(branch, commit)
      create_release(notes) unless release
      url = check_existing_release(github_release, verify_tag_and_branch(branch, commit), notes)
      verify_published_installation(commit, url)
      url
    end

    private

    def git(...) = @commands.git(...)
    def branch_ref(branch) = "refs/heads/#{branch}"

    def remote_refs(branch)
      output = git('ls-remote', '--symref', @remote, 'HEAD', branch_ref(branch), @tag_ref, "#{@tag_ref}^{}")
      output.lines.filter_map do |line|
        value, name = line.strip.split("\t", 2)
        next if name == 'HEAD' && !value.start_with?('ref: ')

        [name, value.delete_prefix('ref: ')]
      end.to_h
    end

    def local_tag
      format = '--format=%(objecttype)%09%(objectname)%09%(*objectname)%09%(refname)'
      git('for-each-ref', format, @tag_ref).lines.filter_map do |line|
        type, object, target, ref = line.chomp.split("\t", 4)
        [type, object, target] if ref == @tag_ref
      end.first
    end

    def check_existing_tag(refs, commit)
      type, object, target = local_tag
      if type && (type != 'tag' || target != commit || (refs[@tag_ref] && refs[@tag_ref] != object))
        raise ArgumentError, "Existing local tag #{@tag} conflicts with the intended release commit or remote tag"
      end
      return unless refs.key?(@tag_ref) && refs["#{@tag_ref}^{}"] != commit

      raise ArgumentError, "Existing remote tag #{@tag} does not annotate the intended release commit"
    end

    def push_tag_and_branch(branch, commit, remote_commit)
      parent = git('rev-parse', "#{commit}^").strip
      unless [parent, commit].include?(remote_commit)
        raise ArgumentError, 'Land the source changes on the remote default branch before publishing'
      end

      git('tag', '-a', @tag, commit, '-m', "Comprehension Workflow #{@tag}") unless local_tag
      _, object, target = local_tag
      raise ArgumentError, "Local tag #{@tag} changed before push" unless target == commit

      git('push', '--atomic', '--no-follow-tags', @remote, "#{commit}:#{branch_ref(branch)}", "#{object}:#{@tag_ref}")
    end

    def verify_tag_and_branch(branch, commit)
      refs = remote_refs(branch)
      check_existing_tag(refs, commit)
      raise ArgumentError, "Remote tag #{@tag} is missing after push" unless refs.key?(@tag_ref)

      git('merge-base', '--is-ancestor', commit, refs.fetch(branch_ref(branch)))
      refs
    end

    def github_release
      output = @commands.run('gh', 'api', '--hostname', 'github.com', '--paginate', '--slurp',
                             "repos/#{@repo}/releases?per_page=100")
      matches = JSON.parse(output).flatten(1).select { |release| release.fetch('tag_name') == @tag }
      raise ArgumentError, "Multiple GitHub Releases match #{@tag}" if matches.size > 1

      matches.first
    end

    def check_existing_release(release, refs, notes)
      if release && refs.key?(@tag_ref) && release['draft'] == false && release['prerelease'] == false &&
         release['name'] == @tag && release['body'].to_s.strip == notes.strip && !release['html_url'].to_s.empty?
        return release.fetch('html_url')
      end

      raise ArgumentError, "GitHub Release #{@tag} is missing or conflicts. Inspect it before retrying."
    end

    def create_release(notes)
      Tempfile.create('cw-release-notes') do |file|
        file.write("#{notes}\n")
        file.flush
        @commands.run('gh', 'release', 'create', @tag, '--repo', "github.com/#{@repo}", '--verify-tag',
                      '--title', @tag, '--notes-file', file.path)
      end
    end

    def verify_published_installation(commit, url)
      verify_installation(commit)
    rescue ArgumentError, JSON::ParserError, SystemCallError => e
      raise ArgumentError, "Release published at #{url}, but installation verification failed.\n#{e.message}"
    end

    def verify_installation(commit)
      Dir.mktmpdir('cw-verify-release-') do |directory|
        env = isolated_env(directory)
        @commands.run('npx', '--yes', SKILLS_CLI, 'add', "#{@repo}@#{@tag}", '--agent', 'codex', '--yes',
                      env:, directory:)
        root = File.join(directory, '.agents/skills')
        SkillPackage::DIRECTORIES.each do |package|
          checksums = git('show', "#{commit}:#{package}/#{SkillPackage::CHECKSUMS}")
          verify_installed_files(File.join(root, File.basename(package)), checksums)
        end
        verify_installed_commands(directory, root, env)
      end
    end

    def verify_installed_commands(directory, root, env)
      launcher = File.join(root, SkillPackage::NAME, SkillPackage::LAUNCHER)
      output = @commands.run(RbConfig.ruby, launcher, '--project', directory, '--slice', 'release-smoke', 'status',
                             directory:)
      unless JSON.parse(output)['action'] == 'initialize'
        raise ArgumentError, "The #{@tag} installed Controller did not return the expected status"
      end

      policy = File.join(root, SkillPackage::WALKTHROUGH_NAME, SkillPackage::POLICY_LAUNCHER)
      output = @commands.run(RbConfig.ruby, policy, '--project', directory, 'walkthrough', env:, directory:)
      return if JSON.parse(output) == []

      raise ArgumentError, "The #{@tag} installed Walkthrough did not use policy defaults"
    end

    def verify_installed_files(installed, checksums)
      actual = File.binread(File.join(installed, SkillPackage::CHECKSUMS))
      return if actual == checksums && actual.lines.all? do |line|
        digest, path = line.chomp.split('  ', 2)
        Digest::SHA256.file(File.join(installed, path)).hexdigest == digest
      end

      raise ArgumentError, "The installed #{@tag} Skill package differs from the release commit"
    end

    def isolated_env(directory)
      {
        'HOME' => File.join(directory, 'home'), 'XDG_CONFIG_HOME' => File.join(directory, 'config'),
        'XDG_DATA_HOME' => File.join(directory, 'data'), 'XDG_STATE_HOME' => File.join(directory, 'state'),
        'CODEX_HOME' => nil, 'INSTALL_INTERNAL_SKILLS' => nil, 'CW_PERSONAL_POLICY_DIR' => nil,
        'npm_config_cache' => File.join(directory, 'npm'), 'DISABLE_TELEMETRY' => '1'
      }
    end
  end
end
