# frozen_string_literal: true

require 'tmpdir'
require_relative '../../skills/cw/runtime/lib/comprehension_workflow/artifacts'

RSpec.describe ComprehensionWorkflow::Design::Diff do
  let(:artifacts) { ComprehensionWorkflow::Artifacts.new(@project, 'example') }
  let(:error) { ComprehensionWorkflow::ArtifactError }

  around do |example|
    Dir.mktmpdir('cw-design-diff') do |project|
      @project = project
      example.run
    end
  end

  before do
    artifacts.create('slice_id' => 'example', 'title' => 'Example', 'goal' => 'Test diff',
                     'scope' => 'Design MVP', 'created_at' => '2026-12-11T00:00:00Z')
  end

  it 'requires at least two versions for default diff' do
    artifacts.draft("# Example\n\nLine 1\n")
    expect { artifacts.diff }.to raise_error(error, /at least two/)
    expect { artifacts.diff('v1') }.to raise_error(error, /both FROM and TO/)
  end

  it 'produces an exact unified diff between adjacent and explicit versions' do
    artifacts.draft("# Example\n\nLine 1\n")
    artifacts.feedback('feedback' => 'Update line 1')
    artifacts.draft("# Example\n\nLine 2\n")
    artifacts.feedback('feedback' => 'Add line 3')
    artifacts.draft("# Example\n\nLine 2\nLine 3\n")

    latest = artifacts.diff
    expect(latest.dig('from', 'version')).to eq('v2')
    expect(latest.dig('to', 'version')).to eq('v3')
    expect(latest['changed']).to be(true)
    expect(latest['diff']).to include('--- versions/v2/v2.md', '+++ versions/v3/v3.md', '+Line 3')
    expect(latest['editor_command']).to include('code --diff')

    span = artifacts.diff('v1', 'v3')
    expect(span['diff']).to include('-Line 1', '+Line 2', '+Line 3')
  end
end
