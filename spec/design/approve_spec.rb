# frozen_string_literal: true

require 'tmpdir'
require_relative '../../skills/cw/runtime/lib/comprehension_workflow/artifacts'

RSpec.describe ComprehensionWorkflow::Design::Approve do
  let(:artifacts) { ComprehensionWorkflow::Artifacts.new(@project, 'example') }
  let(:error) { ComprehensionWorkflow::ArtifactError }

  around do |example|
    Dir.mktmpdir('cw-design-approve') do |project|
      @project = project
      example.run
    end
  end

  before do
    artifacts.create('slice_id' => 'example', 'title' => 'Example', 'goal' => 'Test approve',
                     'scope' => 'Design MVP', 'created_at' => '2026-12-11T00:00:00Z')
  end

  it 're-reads vN.md from disk so manual human edits are captured in the locked SHA-256' do
    draft = artifacts.draft("# Example\n\n## Goal & Scope\n\nInitial.\n")
    edited = "# Example\n\n## Goal & Scope\n\nHuman edited wording.\n"
    File.write(draft.fetch('absolute_path'), edited)

    approval = artifacts.approve('human_response' => 'Approved after my edit')
    expect(approval.dig('design', 'sha256')).to eq(Digest::SHA256.hexdigest(edited))
    expect(approval['decision']).to eq('approve')
    expect(artifacts.status).to include('phase' => 'requirement_extraction', 'action' => 'extract', 'version' => 'v1')

    File.write(draft.fetch('absolute_path'), "#{edited}\nTampered after approval.\n")
    expect { artifacts.status }.to raise_error(error, /SHA-256/)
  end

  it 'supports empty approval options and prevents changing a saved approval' do
    artifacts.draft("# Example\n\n## Goal & Scope\n\nInitial.\n")
    saved = artifacts.approve
    expect(saved['human_response']).to eq('Approved')
    expect(artifacts.approve).to eq(saved)
    expect { artifacts.feedback('feedback' => 'Too late') }.to raise_error(error, /cannot be changed/)
  end
end
