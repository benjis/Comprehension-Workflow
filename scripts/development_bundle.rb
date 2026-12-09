# frozen_string_literal: true

require 'json'
require 'open3'
require_relative 'skill_package'

module ComprehensionWorkflow
  # Builds and verifies a self-contained cw-dev package from the current checkout.
  class DevelopmentBundle
    NAME = 'cw-dev'
    PROVENANCE = 'DEV-BUILD'
    OWNER = 'comprehension-workflow/dev-install'
    CHECKSUMS = SkillPackage::CHECKSUMS
    REQUIRED = ['SKILL.md', 'references/interaction.md', 'references/implementation-workflow.md',
                'assets/design-draft.md', SkillPackage::LAUNCHER, 'runtime/VERSION'].freeze
    DEVELOPMENT_INSTRUCTIONS = <<~MARKDOWN
      ## Development installation

      Use this Skill's bundled references, assets, and runtime. Run
      `runtime/bin/comprehension-artifacts` relative to this SKILL.md. Use `cw-dev`
      when showing chat commands, including when the bundled runtime suggests `cw`.
    MARKDOWN

    # @param source [String] path to the CW checkout
    # @param root [String] fresh destination for the development package
    # @return [Hash] verified build provenance
    def self.build(source, root)
      metadata = source_identity(source).merge('managed_by' => OWNER, 'skill' => NAME)
      SkillPackage.new(source).build(root)
      adapt_instructions(root)
      sums = file_digests(root).except(CHECKSUMS)
      metadata['content_sha256'] = Digest::SHA256.hexdigest(manifest(sums))
      provenance_path = File.join(root, PROVENANCE)
      File.write(provenance_path, "#{JSON.pretty_generate(metadata)}\n")
      sums[PROVENANCE] = Digest::SHA256.file(provenance_path).hexdigest
      File.write(File.join(root, CHECKSUMS), manifest(sums))
      verify(root)
    end

    # @param root [String] staged or installed development package
    # @return [Hash] verified build provenance
    def self.verify(root)
      metadata = read_provenance(root)
      sums = file_digests(root).except(CHECKSUMS)
      unless (REQUIRED - sums.keys).empty? && skill_name?(File.join(root, 'SKILL.md'), NAME)
        raise ArgumentError, "#{root}: incomplete or incorrectly named cw-dev bundle"
      end

      content_sha = Digest::SHA256.hexdigest(manifest(sums.except(PROVENANCE)))
      if metadata['content_sha256'] != content_sha || File.binread(File.join(root, CHECKSUMS)) != manifest(sums).b
        raise ArgumentError, "#{root}: cw-dev integrity check failed"
      end

      metadata
    end

    def self.source_identity(source)
      { 'source_commit' => git(source, 'rev-parse', '--verify', 'HEAD'),
        'source_branch' => git(source, 'branch', '--show-current')[/\S.*/],
        'working_tree_dirty' => !git(source, 'status', '--porcelain', '--untracked-files=normal').empty? }
    end
    private_class_method :source_identity

    def self.git(source, *)
      output, error, status = Open3.capture3('git', '--no-optional-locks', '-C', source, *)
      raise ArgumentError, "Could not read source Git information: #{error.strip}" unless status.success?

      output.strip
    end
    private_class_method :git

    def self.adapt_instructions(root)
      entry = File.join(root, 'SKILL.md')
      raise ArgumentError, 'Expected the source Skill metadata to name cw' unless skill_name?(entry, SkillPackage::NAME)

      text = File.read(entry).sub(/^name: cw$/, "name: #{NAME}")
      text = text.sub(/^description: /, 'description: Development build for explicit cw-dev dogfooding. ')
      text = text.sub('Accepts cw subcommands', 'Accepts cw-dev subcommands')
      File.write(entry, "#{text.rstrip}\n\n#{DEVELOPMENT_INSTRUCTIONS}")

      Dir.glob('{SKILL.md,references/**/*.md,assets/**/*.md}', base: root).each do |relative|
        path = File.join(root, relative)
        content = File.read(path).gsub('/installed/cw/', '/installed/cw-dev/')
        File.write(path, content.gsub(/`cw(?=[ `])/, '`cw-dev'))
      end
    end
    private_class_method :adapt_instructions

    def self.skill_name?(entry, name)
      opening, metadata, body = File.read(entry).split(/^---[ \t]*$/, 3)
      opening == '' && body && metadata.lines.map(&:strip).grep(/^name:/) == ["name: #{name}"]
    end
    private_class_method :skill_name?

    def self.read_provenance(root)
      path = File.join(root, PROVENANCE)
      record = JSON.parse(File.binread(path)) if File.lstat(path).file?
      return record if record.is_a?(Hash) && record.values_at('managed_by', 'skill') == [OWNER, NAME]

      raise ArgumentError, "#{root}: cw-dev is not managed by bin/dev-install"
    rescue Errno::ENOENT, JSON::ParserError
      raise ArgumentError, "#{root}: cw-dev is not managed by bin/dev-install"
    end
    private_class_method :read_provenance

    def self.file_digests(root)
      Dir.glob('**/*', File::FNM_DOTMATCH, base: root).reject { |relative| relative == '.' }.filter_map do |relative|
        path = File.join(root, relative)
        stat = File.lstat(path)
        next if stat.directory? && !Dir.empty?(path)

        unless stat.file? && !relative.match?(/[\r\n\\]/)
          raise ArgumentError, "#{path}: unexpected entry in cw-dev bundle"
        end

        [relative, Digest::SHA256.file(path).hexdigest]
      end.to_h
    end
    private_class_method :file_digests

    def self.manifest(sums)
      sums.sort.map { |relative, digest| "#{digest}  #{relative}\n" }.join
    end
    private_class_method :manifest
  end
end
