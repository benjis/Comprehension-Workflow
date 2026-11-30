# frozen_string_literal: true

module ComprehensionWorkflow
  # Keeps the changelog entry and GitHub Release body in sync.
  class ReleaseNotes
    HEADING = /^## (.+)\n/

    # @param changelog [String] current changelog
    # @param version [String] target release version
    def initialize(changelog, version)
      @changelog = changelog
      @version = version
    end

    # @param supplied [String, nil] reviewed user-facing notes
    # @return [String] changelog with the release entry
    def prepare(supplied)
      first = @changelog.match(HEADING)
      return checked_existing(supplied) if first && first[1] == @version

      raise ArgumentError, "Changelog already contains #{@version} out of order" if headings.include?(@version)

      position = first ? first.begin(0) : @changelog.length
      tail = @changelog[position..]
      if first && first[1] == 'Unreleased'
        unreleased = entry_body(tail)
        validate_match(unreleased, supplied) unless unreleased.empty?
        supplied ||= unreleased
        tail = @changelog[first.end(0)..].sub(/\A.*?(?=^## |\z)/m, '')
      end
      supplied = supplied.to_s.strip
      raise ArgumentError, 'Use --notes FILE or fill in ## Unreleased with release notes' if supplied.empty?
      raise ArgumentError, 'Use ### headings within the release notes' if supplied.match?(/^## /)

      updated = "#{@changelog[0...position].rstrip}\n\n## #{@version}\n\n#{supplied}\n\n#{tail}"
      "#{updated.rstrip}\n"
    end

    # @return [String] nonempty notes for the first, unique release section
    def body
      first = @changelog.match(HEADING)
      if !first || first[1] != @version || headings.count(@version) != 1
        raise ArgumentError, "Expected one top changelog section for #{@version}"
      end

      notes = entry_body(@changelog[first.begin(0)..])
      raise ArgumentError, "Changelog notes for #{@version} are empty" if notes.empty?

      notes
    end

    private

    def headings = @changelog.scan(HEADING).flatten
    def entry_body(section) = section.lines.drop(1).take_while { |line| !line.start_with?('## ') }.join.strip

    def checked_existing(supplied)
      validate_match(body, supplied)
      @changelog
    end

    def validate_match(existing, supplied)
      raise ArgumentError, 'Supplied notes differ from the changelog entry' if supplied && supplied.strip != existing
    end
  end
end
