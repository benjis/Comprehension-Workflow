# frozen_string_literal: true

require 'tmpdir'
require_relative '../../skills/cw/runtime/lib/comprehension_workflow/artifacts'

RSpec.describe ComprehensionWorkflow::Design::Draft do
  let(:artifacts) { ComprehensionWorkflow::Artifacts.new(@project, 'example') }
  let(:error) { ComprehensionWorkflow::ArtifactError }
  let(:v1_text) { "# Example\n\n## Goal & Scope\n\nInitial draft.\n" }
  let(:v2_text) { "# Example\n\n## Goal & Scope\n\nRevised draft.\n" }

  around do |example|
    Dir.mktmpdir('cw-design-draft') do |project|
      @project = project
      example.run
    end
  end

  before do
    artifacts.create('slice_id' => 'example', 'title' => 'Example', 'goal' => 'Test draft',
                     'scope' => 'Design MVP', 'created_at' => '2026-12-11T00:00:00Z')
  end

  it 'saves v1.md and increments integer versions on feedback or design defect' do
    d1 = artifacts.draft(v1_text)
    expect(d1).to include('version' => 'v1', 'path' => 'versions/v1/v1.md')
    expect(d1).not_to have_key('diff')
    expect(File.read(d1.fetch('absolute_path'))).to eq(v1_text)
    expect(artifacts.status).to include('phase' => 'design_review', 'action' => 'decide', 'version' => 'v1')

    artifacts.feedback('feedback' => 'Clarify scope.')
    expect(artifacts.status).to include('phase' => 'design', 'action' => 'revise', 'version' => 'v1')

    d2 = artifacts.draft(v2_text)
    expect(d2).to include('version' => 'v2', 'path' => 'versions/v2/v2.md')
    expect(d2.fetch('diff')).to include('changed' => true,
                                        'from' => include('version' => 'v1'),
                                        'to' => include('version' => 'v2'))
    expect(d2.dig('diff', 'diff')).to include('-Initial draft.', '+Revised draft.')
    expect(artifacts.status).to include('phase' => 'design_review', 'action' => 'decide', 'version' => 'v2')
  end

  it 'is idempotent for identical bytes in decide, and blocks unrevised drafts' do
    d1 = artifacts.draft(v1_text)
    expect(artifacts.draft(v1_text)).to eq(d1)
    expect { artifacts.draft(v2_text) }.to raise_error(error, /record feedback/)

    artifacts.feedback('feedback' => 'Change something.')
    expect { artifacts.draft(v1_text) }.to raise_error(error, /revise the Design Draft/)
  end

  it 'increments to vN+1 after a recorded design defect' do
    d1 = artifacts.draft(v1_text)
    artifacts.approve
    approval = { 'design' => d1.slice('slice_id', 'version', 'path', 'sha256'),
                 'approval' => 'versions/v1/decision.json' }
    artifacts.write('versions/v1/design-defect.json',
                    approval.merge('phase' => 'verification', 'design_location' => 'Goal & Scope',
                                   'reason' => 'Missing rule', 'impact' => 'Blocks completion',
                                   'recorded_at' => '2026-12-11T00:00:00Z', 'evidence' => []))
    expect(artifacts.status).to include('phase' => 'design', 'action' => 'revise', 'version' => 'v1')
    expect(artifacts.draft(v2_text)).to include('version' => 'v2', 'path' => 'versions/v2/v2.md')
  end
end
