# frozen_string_literal: true

require_relative 'prepare_typed_focus_review'

project, assessments_path = ARGV
artifacts, design = PrepareTypedFocusReview.prepare(project)
input = PrepareTypedFocusReview.assessment_input(artifacts, design)
File.write(assessments_path, "#{JSON.pretty_generate(input)}\n")
artifacts.write('versions/v2.0/clarifications/1.json',
                'design' => design, 'question' => 'Does choosing Focus approve this review?',
                'answer' => 'Approval is a separate decision.', 'recorded_at' => Time.now.utc.iso8601)
puts JSON.generate(design)
