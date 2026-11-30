# frozen_string_literal: true

require_relative 'artifact_store'
require_relative 'design_block_index'
require_relative 'review_html'
require_relative 'typed_review_focus'

module ComprehensionWorkflow
  # Checks the requested design identity and derives the index without changing slice state.
  class DesignIndexQuery
    # @param store [ArtifactStore] the slice's artifact store
    # @param recovery [RecoveryChecks] checker for the existing slice history
    # @param version [String] the saved design version to query
    # @param expected_sha256 [String] the hash of the draft being queried
    # @return [Hash] design identity and source locations in the checked draft
    def self.read(store, recovery, version, expected_sha256)
      design, markdown = checked_draft(store, recovery, version, expected_sha256)
      DesignBlockIndex.build(design, markdown)
    end

    # @param artifacts [Artifacts] access to the slice and its review
    # @param recovery [RecoveryChecks] checker for the existing slice history
    # @param version [String] the saved design version to render
    # @param expected_sha256 [String] the hash of the draft being rendered
    # @param assessments [Hash, nil] optional B3 input for a pending review
    # @return [String] the offline page for the checked draft
    def self.html(artifacts, recovery, version, expected_sha256, assessments)
      design, markdown = checked_draft(artifacts.store, recovery, version, expected_sha256)
      index = DesignBlockIndex.build(design, markdown)
      focus = ReviewFocus.for_design(artifacts, index, assessments) unless assessments.nil?
      ReviewHtml.render(markdown, index, focus)
    end

    # @param artifacts [Artifacts] access to the saved design and pending review
    # @param recovery [RecoveryChecks] checker for historical artifacts
    # @param version [String] pending design version to render
    # @param expected_sha256 [String] SHA-256 of that design
    # @param assessments [Hash] B3 input used to build the typed context
    # @return [String] offline HTML for the exact checked design and recommendations
    def self.focus_html(artifacts, recovery, version, expected_sha256, assessments)
      design, markdown = checked_draft(artifacts.store, recovery, version, expected_sha256)
      unless artifacts.store.numbered("versions/#{version}/focus-bases").empty?
        raise ArtifactError, 'Render the prepared Focus Basis with focus-review-html VERSION SHA'
      end
      unless artifacts.status.values_at('phase', 'action', 'version') == ['design_review', 'decide', version]
        raise ArtifactError, 'Typed Focus controls require the requested design to be pending a decision'
      end

      context = artifacts.focus_context(assessments).to_h
      unless context.fetch('design') == design
        raise ArtifactError, 'Focus context Design Identity does not match the requested draft'
      end

      index = DesignBlockIndex.build(design, markdown)
      ReviewHtml.render(markdown, index, typed_focus: TypedReviewFocus.new(context, index))
    end

    # @param store [ArtifactStore] slice containing the saved draft
    # @param design [Hash] exact Design Identity selected under the slice lock
    # @param context [FocusContext] rebuilt from the persisted Basis
    # @param submission_enabled [Boolean] show the decision form during a live review
    # @param overrides [Array<Hash>, nil] existing Selection for the active Basis
    # @return [String] review rendered against the persisted Focus Basis
    def self.render_prepared_focus(store, design, context, submission_enabled:, overrides:)
      checked, markdown = store.read_design(design.fetch('version'))
      data = context.to_h
      unless checked == design && data.fetch('design') == design
        raise ArtifactError, 'Prepared Focus Basis does not match the saved Design Identity'
      end

      index = DesignBlockIndex.build(design, markdown)
      focus = TypedReviewFocus.new(data, index, submission_enabled:, overrides:)
      ReviewHtml.render(markdown, index, typed_focus: focus)
    end

    # @param store [ArtifactStore] the slice's artifact store
    # @param recovery [RecoveryChecks] checker for the existing slice history
    # @param version [String] the saved design version to query
    # @param expected_sha256 [String] the hash of the draft being queried
    # @return [Array<Hash, String>] design identity and the exact checked Markdown
    def self.checked_draft(store, recovery, version, expected_sha256)
      unless version.is_a?(String) && ArtifactStore::VERSION.match?(version)
        raise ArtifactError, 'Invalid design version'
      end

      unless expected_sha256.is_a?(String) && ArtifactStore::DIGEST.match?(expected_sha256)
        raise ArtifactError, 'Expected a SHA-256 with 64 lowercase hexadecimal characters'
      end

      recovery.validate!
      design, markdown = store.read_design(version)
      unless design.fetch('sha256') == expected_sha256
        raise ArtifactError, "#{design.fetch('path')}: SHA-256 does not match this version"
      end

      [design, markdown]
    end

    private_class_method :checked_draft
  end
end
