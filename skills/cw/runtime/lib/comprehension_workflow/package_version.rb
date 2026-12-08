# frozen_string_literal: true

module ComprehensionWorkflow
  # Reads the same release version in development and in a packaged Skill.
  module PackageVersion
    # @param root [String] checkout or packaged runtime root
    # @return [String] release version saved in VERSION
    def self.read(root = File.expand_path('../..', __dir__))
      version = File.read(File.join(root, 'VERSION')).strip
      raise ArgumentError, 'VERSION must contain MAJOR.MINOR.PATCH' unless /\A\d+\.\d+\.\d+\z/.match?(version)

      version
    end
  end
end
