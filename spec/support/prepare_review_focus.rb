# frozen_string_literal: true

require 'json'
require 'open3'
require 'rbconfig'
require 'tmpdir'
require_relative '../../lib/comprehension_workflow/artifacts'

# Generates an offline browser fixture from a synthetic design in a temporary project.
module PrepareReviewFocus
  ROOT = File.expand_path('../..', __dir__)
  SLICE = 'retry-review'
  DRAFT = File.expand_path('../fixtures/review_html/retry-review.md', __dir__)
  CLI = File.join(ROOT, 'bin/comprehension-artifacts')

  module_function

  # @param focused_path [String] destination for the HTML with the Focus controls
  # @param plain_path [String] destination for the C1 comparison HTML
  # @return [void]
  def generate(focused_path, plain_path)
    Dir.mktmpdir do |project|
      artifacts = ComprehensionWorkflow::Artifacts.new(project, SLICE)
      artifacts.create('slice_id' => SLICE, 'title' => 'Retry decision review', 'goal' => 'Review a saved decision',
                       'scope' => 'Offline review browser test',
                       'created_at' => '2026-11-26T10:00:00Z')
      design = artifacts.draft('v1.0', File.read(DRAFT, encoding: 'UTF-8'))
      artifacts.review('v1.0')
      args = design.values_at('version', 'sha256')
      blocks = artifacts.design_index(*args).fetch('blocks')
      assessment_input = { 'design' => design, 'blocks' => assessments(blocks) }
      File.binwrite(focused_path, html(project, args + ['-'], input: JSON.generate(assessment_input)))
      File.binwrite(plain_path, html(project, args))
    end
  end

  def assessments(blocks)
    first, second, third = blocks.map { |block| block.dig('range', 'start_line') }
    { 'BLOCK-001' => {
      'assessments' => [assessment(first, 'architecture_boundary', 'Freeze and publish the Policy in the slice lock.')],
      'needs_context' => [question(first, 'Who owns the retry if review preparation is interrupted?'),
                          question(first + 1, 'Which record wins if preparation is retried?')]
    }, 'BLOCK-002' => {
      'assessments' => [assessment(second, 'public_interface', 'The submitted decision binds to the shown snapshot.')]
    }, 'BLOCK-003' => { 'needs_context' => [question(third, 'How should the reader recover a missing snapshot?')] } }
  end

  def assessment(line, category, reason)
    { 'line' => line, 'category' => category, 'reason' => reason }
  end

  def question(line, reason)
    { 'line' => line, 'reason' => reason }
  end

  def html(project, args, input: '')
    html, error, status = Open3.capture3(RbConfig.ruby, CLI, '--project', project, '--slice', SLICE,
                                         'review-html', *args, stdin_data: input)
    raise error unless status.success?

    html
  end
end

PrepareReviewFocus.generate(*ARGV)
