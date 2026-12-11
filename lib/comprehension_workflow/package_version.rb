# frozen_string_literal: true

module ComprehensionWorkflow
  # Reads the same release version in development and in a packaged Skill.
  module PackageVersion
    # @param root [String] checkout or packaged runtime root
    # @return [String] release version saved in VERSION
    def self.read(root = File.expand_path('../..', __dir__))
      version = File.read(File.join(root, 'VERSION')).strip
      unless /\A\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?\z/.match?(version)
        raise ArgumentError, 'VERSION must contain MAJOR.MINOR.PATCH'
      end

      version
    end
  end
end
