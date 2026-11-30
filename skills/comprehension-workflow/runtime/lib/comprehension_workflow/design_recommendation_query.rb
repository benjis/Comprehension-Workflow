# frozen_string_literal: true

require_relative 'block_recommendation'

module ComprehensionWorkflow
  # Binds semantic assessments to a saved draft and the effective Policy.
  class DesignRecommendationQuery
    extend RecordFields

    # @param artifacts [Artifacts] access to the saved draft index and target project
    # @param input [Hash] design identity and one assessment entry per block
    # @return [Hash] checked identity and recommendations in design order
    # @raise [ArtifactError] if the design, assessments, or effective policy cannot be used
    def self.read(artifacts, input)
      read_with_index(artifacts, input)[1]
    end

    # @param artifacts [Artifacts] access to the saved draft and Policy
    # @param input [Hash] B3 assessment input
    # @return [Array<Hash, Hash, Hash>] checked index, B3 recommendations, and effective Policy
    def self.read_with_index(artifacts, input)
      design = design_identity(input)
      index = artifacts.design_index(design['version'], design['sha256'])
      recommendations, policy_review = resolve(artifacts, index, input)
      [index, recommendations, policy_review]
    end

    # @param artifacts [Artifacts] access to the effective Policy for the review
    # @param index [Hash] index of the checked design being presented
    # @param input [Hash] B3 assessment input
    # @return [Array<Hash, Hash>] recommendations and the Policy used to calculate them
    def self.resolve(artifacts, index, input)
      design = design_identity(input)
      assert(design == index.fetch('design'), 'design identity does not match the saved draft')
      policy_review = artifacts.policy_for_design(design['version'], design['sha256'])
      [evaluate(index, policy_review, input), policy_review]
    end

    # @param index [Hash] index of the checked design
    # @param policy_review [Hash] effective Policy for that design
    # @param input [Hash] B3 assessment input
    # @return [Hash] checked Block recommendations and evidence
    def self.evaluate(index, policy_review, input)
      assert(design_identity(input) == index.fetch('design'), 'design identity does not match the saved draft')
      BlockRecommendation.build(index, policy_review.fetch('policy'), input.fetch('blocks'))
    end

    def self.design_identity(input)
      assert(input.is_a?(Hash), 'recommendation input must be an object')
      assert(input.keys.size == 2 && (%w[design blocks] - input.keys).empty?,
             "expected design and blocks keys, got #{input.keys.inspect}")
      design = input.fetch('design')
      assert(design.is_a?(Hash) && design.keys.size == 4 && (%w[slice_id version path sha256] - design.keys).empty?,
             'design: expected slice_id, version, path, and sha256')
      design
    end

    private_class_method :design_identity
  end
end
