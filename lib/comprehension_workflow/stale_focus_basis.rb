# frozen_string_literal: true

require_relative 'artifact_error'

module ComprehensionWorkflow
  # Identifies a selection that belongs to a different recommendation basis.
  class StaleFocusBasis < ArtifactError
    attr_reader :selected_basis_sha256, :current_basis_sha256

    # @param selected_basis_sha256 [String] basis carried by the original choice
    # @param current_basis_sha256 [String] basis of the context being resolved
    def initialize(selected_basis_sha256, current_basis_sha256)
      @selected_basis_sha256 = selected_basis_sha256
      @current_basis_sha256 = current_basis_sha256
      super("Stale Focus basis: selected #{selected_basis_sha256}, current #{current_basis_sha256}")
    end
  end
end
