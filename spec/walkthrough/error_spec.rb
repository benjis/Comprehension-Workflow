# frozen_string_literal: true

require_relative '../../lib/comprehension_workflow/walkthrough/error'

RSpec.describe ComprehensionWorkflow::Walkthrough::Error do
  it 'stores code and message and serializes to an error hash' do
    error = described_class.new('not_git_repo', 'Target directory is not inside a Git repository.')

    expect(error).to be_a(StandardError)
    expect(error.code).to eq('not_git_repo')
    expect(error.message).to eq('Target directory is not inside a Git repository.')
    expect(error.to_h).to eq(
      'error' => 'not_git_repo',
      'message' => 'Target directory is not inside a Git repository.'
    )
  end
end
