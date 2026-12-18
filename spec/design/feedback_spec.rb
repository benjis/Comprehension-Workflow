# frozen_string_literal: true

require 'tmpdir'
require_relative '../../skills/cw/runtime/lib/comprehension_workflow/artifacts'

RSpec.describe ComprehensionWorkflow::Design::Feedback do
  let(:artifacts) { ComprehensionWorkflow::Artifacts.new(@project, 'example') }
  let(:error) { ComprehensionWorkflow::ArtifactError }

  around do |example|
    Dir.mktmpdir('cw-design-feedback') do |project|
      @project = project
      example.run
    end
  end

  before do
    artifacts.create('slice_id' => 'example', 'title' => 'Example', 'goal' => 'Test feedback',
                     'scope' => 'Design MVP', 'created_at' => '2026-12-11T00:00:00Z')
    artifacts.draft("# Example\n\n## Goal & Scope\n\nInitial.\n")
  end

  it 'saves feedback, supports idempotent retry, and links supersedes on v2' do
    saved = artifacts.feedback('feedback' => 'Clarify errors.')
    expect(saved).to include('decision' => 'feedback', 'overall_feedback' => 'Clarify errors.')
    expect(artifacts.feedback('feedback' => 'Clarify errors.')).to eq(saved)
    expect { artifacts.feedback('feedback' => 'Different') }.to raise_error(error, /cannot be changed/)

    artifacts.draft("# Example\n\n## Goal & Scope\n\nRevised.\n")
    second = artifacts.feedback('feedback' => 'Add edge case.')
    expect(second['supersedes']).to eq('versions/v1/decision.json')
  end

  it 'rejects empty feedback or unsupported fields' do
    expect { artifacts.feedback('feedback' => '   ') }.to raise_error(error, /nonempty text/)
    expect { artifacts.feedback('feedback' => 'Ok', 'extra' => 1) }.to raise_error(error, /unsupported/)
    expect { artifacts.feedback('overall_feedback' => 'Legacy') }.to raise_error(error, /unsupported/)
  end
end
