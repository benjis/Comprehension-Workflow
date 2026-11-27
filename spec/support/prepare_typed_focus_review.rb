# frozen_string_literal: true

require 'json'
require 'open3'
require 'rbconfig'
require 'tmpdir'
require_relative '../../lib/comprehension_workflow/artifacts'

# Prepares a fresh snapshot-backed review from a synthetic design.
module PrepareTypedFocusReview
  ROOT = File.expand_path('../..', __dir__)
  SLICE = 'typed-review-test'
  DRAFT = File.expand_path('../fixtures/typed_review_focus/checked_review.md', __dir__)
  CLI = File.join(ROOT, 'bin/comprehension-artifacts')

  module_function

  # @param output [String] path for the standalone HTML
  # @param stress [Boolean] generate a separate synthetic layout case
  # @return [void]
  def generate(output, stress: false)
    Dir.mktmpdir do |project|
      artifacts, design = prepare(project, stress:)
      input = assessment_input(artifacts, design)
      File.binwrite(output, render(project, design, input))
    end
  end

  # @param project [String] temporary project directory
  # @param stress [Boolean] create a stress draft with a crowded method
  # @return [Array<ComprehensionWorkflow::Artifacts, Hash>] prepared review and draft identity
  def prepare(project, stress: false)
    artifacts = ComprehensionWorkflow::Artifacts.new(project, SLICE)
    artifacts.create('slice_id' => SLICE, 'title' => 'Implementation Policy Escalation',
                     'goal' => 'Review implementation findings', 'scope' => 'Offline review inspection',
                     'created_at' => Time.now.utc.iso8601)
    draft = File.read(DRAFT, encoding: 'UTF-8')
    artifacts.draft('v1.0', draft)
    revised = "#{draft}\nRevision: review the recommendation and its evidence together.\n"
    design = artifacts.draft('v2.0', stress ? stress_draft(revised) : revised)
    artifacts.review('v2.0')
    [artifacts, design]
  end

  # @param artifacts [ComprehensionWorkflow::Artifacts] prepared review
  # @param design [Hash] saved Design Identity
  # @return [Hash] complete B3 input for the standard or stress draft
  def assessment_input(artifacts, design)
    index = artifacts.design_index(*design.values_at('version', 'sha256'))
    blocks = index.fetch('blocks').to_h do |block|
      id = block.fetch('id')
      [id, assessment(id, block.dig('range', 'start_line'))]
    end
    { 'design' => design, 'blocks' => blocks }
  end

  def assessment(id, line)
    if id == 'BLOCK-002'
      return {
        'needs_context' => [
          { 'line' => line, 'reason' => 'Which source should be used if the workspace changes during the check?' },
          { 'line' => line, 'reason' => 'Who updates an evidence reference after a file moves?' }
        ]
      }
    end
    category, reason = descriptions(id)
    { 'assessments' => [{ 'category' => category, 'line' => line, 'reason' => reason }] }
  end

  def descriptions(id)
    case id
    when 'BLOCK-001' then ['public_interface', 'The caller sees why the requested attempt or design is rejected.']
    when 'BLOCK-003' then ['architecture_boundary', 'Contract relation governs whether the Policy applies.']
    when 'BLOCK-004' then ['public_interface', 'The caller uses the result to decide the next Workflow action.']
    else ['defensive_programming', 'Routine validation in the synthetic layout fixture.']
    end
  end

  def stress_draft(markdown)
    crowded = (5..28).map do |number|
      format("    BLOCK-%03d | Validate synthetic input | Rationale —\n    Check one routine field.", number)
    end.join("\n")
    marker = 'BLOCK-004 | Return the outcome | Rationale RATIONALE-002'
    markdown.sub('Check evidence reference |', "#{'Very long marker ' * 40}|")
            .sub('  process(source:', "  process(#{'long_parameter: String, ' * 32}source:")
            .sub("    #{marker}", "#{crowded}\n    #{marker}")
  end

  def render(project, design, input)
    html, error, status = Open3.capture3(RbConfig.ruby, CLI, '--project', project, '--slice', SLICE,
                                         'focus-review-html', *design.values_at('version', 'sha256'), '-',
                                         stdin_data: JSON.generate(input))
    raise error unless status.success?

    html
  end
end

if $PROGRAM_NAME == __FILE__
  PrepareTypedFocusReview.generate(ARGV.fetch(0))
  PrepareTypedFocusReview.generate(ARGV[1], stress: true) if ARGV[1]
end
