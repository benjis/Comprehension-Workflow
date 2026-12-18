# frozen_string_literal: true

require_relative '../../skills/cw/runtime/lib/comprehension_workflow/walkthrough/error'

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

  it 'merges optional details into to_h without overriding error or message' do
    error = described_class.new(
      'stale_lock_present',
      'An unfinished walkthrough lock exists.',
      details: { 'baseline_sha' => 'abc123', 'error' => 'ignored' }
    )

    expect(error.details).to eq('baseline_sha' => 'abc123', 'error' => 'ignored')
    expect(error.to_h).to eq(
      'error' => 'stale_lock_present',
      'message' => 'An unfinished walkthrough lock exists.',
      'baseline_sha' => 'abc123'
    )
  end
end
