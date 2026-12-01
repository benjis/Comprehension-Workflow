# frozen_string_literal: true

require 'tmpdir'
require_relative '../lib/comprehension_workflow/review_submission'

RSpec.describe 'Design feedback and revisions' do
  let(:markdown) { File.read(File.join(__dir__, 'fixtures/design_feedback/contact-import.md')) }
  let(:artifacts) { ComprehensionWorkflow::Artifacts.new(@project, 'contact-import') }
  let(:submission) { ComprehensionWorkflow::ReviewSubmission.new(artifacts) }
  let(:error) { ComprehensionWorkflow::ArtifactError }
  let(:annotations) do
    [
      annotation('new_concept', 'CONCEPT-001', 'simplify', 'Let Contact own validation.'),
      annotation('design_rationale', 'RATIONALE-001', 'clarify', 'How does the store publish the batch atomically?'),
      annotation('logical_block', 'BLOCK-001', 'correct', 'Invalid rows must not reserve an email.')
    ]
  end

  around do |example|
    Dir.mktmpdir do |project|
      @project = project
      example.run
    end
  end

  before do
    artifacts.create('slice_id' => 'contact-import', 'title' => 'Import contacts',
                     'goal' => 'Validate and deduplicate contacts', 'scope' => 'Contact import',
                     'created_at' => Time.now.utc.iso8601)
    @first = save_review('v1.0', markdown)
  end

  def annotation(type, id, category, comment)
    { 'target_type' => type, 'target_id' => id, 'category' => category, 'comment' => comment }
  end

  def save_review(version, bytes)
    artifacts.draft(version, bytes).tap { artifacts.review(version) }
  end

  def targets(design)
    artifacts.design_index(*design.values_at('version', 'sha256')).fetch('annotation_targets')
  end

  def feedback(design, rows = annotations)
    { 'schema_version' => 1, 'design' => design, 'decision' => 'feedback',
      'annotations' => rows, 'overall_feedback' => 'Keep the batch import approach.' }
  end

  def revised
    old_steps = "      Reserve the email for duplicate detection.\n      " \
                'Reject the row if its name or email is invalid.'
    new_steps = "      Skip invalid rows using Contact validation.\n      Reserve the email for duplicate detection."
    markdown.sub(/### CONCEPT-001.*?(?=### CONCEPT-002)/m, '')
            .sub('Validate before writing', 'Validate with Contact before writing')
            .sub('so readers see a complete import.', 'using atomic replacement of the completed store file.')
            .sub(old_steps, new_steps)
  end

  it 'indexes all target types in source order and preserves IDs when titles or locations change' do
    expected = {
      'CONCEPT-001' => 'new_concept', 'CONCEPT-002' => 'new_concept', 'RESPONSIBILITY-001' => 'responsibility',
      'DATA-STRUCTURE-001' => 'data_structure', 'DATA-FLOW-001' => 'data_flow',
      'RATIONALE-001' => 'design_rationale', 'BLOCK-001' => 'logical_block'
    }
    first = targets(@first)
    expect(first.map { |row| row.values_at('id', 'target_type') }).to eq(expected.to_a)
    later = save_review('v1.1', revised)
    expect(targets(later).map { |row| row.values_at('id', 'target_type') }).to eq(expected.except('CONCEPT-001').to_a)
    original, changed = [first, targets(later)].map { |rows| rows.find { |row| row['id'] == 'RESPONSIBILITY-001' } }
    expect(changed['range']['start_line']).to be < original['range']['start_line']
    expect(changed['title']).to eq('Validate with Contact before writing')
  end

  it 'rejects duplicate and malformed target headings, and ignores examples in code fences' do
    duplicate = markdown.sub('CONCEPT-002', 'CONCEPT-001')
    invalid = markdown.sub('DATA-STRUCTURE-001', 'DATA-STRUCTURE-1')
    expect { artifacts.draft('v1.1', duplicate) }.to raise_error(error, /Duplicate annotation target ID CONCEPT-001/)
    expect { artifacts.draft('v1.1', invalid) }.to raise_error(error, /level 3 annotation target heading/)
    example = "\n## Examples\n\n```markdown\n### CONCEPT-001 · Duplicate in an example\n```\n"
    expect(targets(save_review('v1.1', markdown + example))).to eq(targets(@first))
  end

  it 'validates annotation fields, target existence, uniqueness, types, categories and meaningful comments' do
    row = annotations.first
    invalid = [
      feedback(@first, []).except('overall_feedback'), feedback(@first, []).merge('overall_feedback' => '  '),
      feedback(@first, nil), feedback(@first, [row, row]), feedback(@first, [row.except('category')]),
      feedback(@first, [row.merge('category' => 'invented')]), feedback(@first, [row.merge('comment' => "\u00a0")]),
      feedback(@first, [row.merge('target_id' => 'CONCEPT-999')]),
      feedback(@first, [row.merge('target_type' => 'responsibility')]),
      feedback(@first).merge('design' => @first.merge('sha256' => '0' * 64)),
      feedback(@first).merge('decision' => 'reject').except('overall_feedback'),
      feedback(@first).merge('decision' => 'approve', 'overrides' => [], 'policy_sha256' => '', 'basis_sha256' => '')
    ]
    invalid.each { |payload| expect { submission.submit(payload) }.to raise_error(error) }
    expect(artifacts.resume).to include('phase' => 'design_review', 'action' => 'decide')
  end

  it 'retains structured feedback through minor and major revisions and requires explicit approval again' do
    result = submission.submit(feedback(@first))
    first_path = 'versions/v1.0/decision.json'
    expect(artifacts.resume).to include('action' => 'revise', 'feedback' => first_path)
    expect(result.fetch('record')).to include('annotations' => annotations, 'design' => @first)
    expect { artifacts.draft('v2.0', revised) }.to raise_error(error, /minor revision/)
    expect { artifacts.draft('v1.2', revised) }.to raise_error(error, /minor revision/)
    expect { artifacts.draft('v1.1', markdown) }.to raise_error(error, /address the saved feedback/)

    second = save_review('v1.1', revised)
    expect(artifacts.review('v1.1')).to include('supersedes' => first_path)
    expect(artifacts.store.read(second.fetch('path'))).to include(
      'using atomic replacement', "Skip invalid rows using Contact validation.\n      Reserve the email"
    )
    expect(artifacts.resume).to include('phase' => 'design_review', 'action' => 'decide', 'design' => second)
    expect { submission.submit(feedback(@first)) }.to raise_error(error, /current design version/)
    expect { submission.submit(feedback(second, [annotations.first])) }.to raise_error(error, /CONCEPT-001/)

    rejection = feedback(second, annotations.drop(1)).except('overall_feedback')
                                                     .merge('decision' => 'reject', 'reason' => 'Stream to the server.')
    result = submission.submit(rejection)
    second_path = 'versions/v1.1/decision.json'
    expect(artifacts.resume).to include('action' => 'revise', 'rejection' => second_path)
    expect(result.fetch('record')).to include('reason' => rejection['reason'], 'annotations' => annotations.drop(1))
    expect { artifacts.draft('v1.2', revised) }.to raise_error(error, /invalid next design version/)

    batch = 'Commit the accepted contacts together using atomic replacement of the completed store file.'
    stream = 'Send accepted contacts individually so the server can process them as they arrive.'
    streaming = revised.sub('written to the contact store', 'sent to the server')
                       .sub('Write the accepted contacts together', 'Stream each accepted contact')
                       .sub(batch, stream)
                       .sub('    Commit the accepted contacts together.', '      Send the accepted contact.')
    third = save_review('v2.0', streaming)
    expect(artifacts.review('v2.0')).to include('supersedes' => second_path)
    expect(artifacts.resume).to include('phase' => 'design_review', 'action' => 'decide', 'design' => third)
    expect(artifacts.store.record(first_path).fetch('annotations')).to eq(annotations)
    expect(artifacts.store.read(@first.fetch('path'))).to eq(markdown.b)
    expect(targets(@first).map { |row| row['id'] }).to include('CONCEPT-001')

    submission.submit(feedback(third, []).merge('overall_feedback' => 'Explain which rows count as accepted.'))
    fourth = save_review('v2.1', streaming.sub('valid contacts are sent', 'valid contacts with unseen emails are sent'))
    expect(artifacts.status).to include('action' => 'decide', 'design' => fourth)
    review = artifacts.review('v2.1')
    response = { 'human_response' => 'Approve Design', 'policy_sha256' => review.dig('policy_snapshot', 'sha256') }
    artifacts.decision(*fourth.values_at('version', 'sha256'), 'approve', response)
    expect(artifacts.resume).to include(
      'phase' => 'requirement_extraction', 'action' => 'extract', 'version' => 'v2.1'
    )
  end

  it 'recovers an old rejection without annotations or a Policy Snapshot' do
    legacy = ComprehensionWorkflow::Artifacts.new(@project, 'legacy-import')
    time = Time.now.utc.iso8601
    legacy.create('slice_id' => 'legacy-import', 'title' => 'Import', 'goal' => 'Read rows',
                  'scope' => 'Legacy import', 'created_at' => time)
    draft = legacy.draft('v1.0', "# Legacy import\n")
    review = 'versions/v1.0/review.json'
    rejection = 'versions/v1.0/decision.json'
    legacy.store.save(review, JSON.generate('design' => draft, 'prepared_at' => time))
    decision = { 'design' => draft, 'review' => review, 'decision' => 'reject',
                 'human_response' => 'Reject', 'reason' => 'Rework', 'recorded_at' => time }
    legacy.store.save(rejection, JSON.generate(decision))
    original = legacy.store.read(rejection)

    expect(legacy.resume).to include('phase' => 'design', 'action' => 'revise', 'rejection' => rejection)
    expect { legacy.draft('v1.1', "# Revised import\n") }.to raise_error(error, /invalid next design version/)
    legacy.draft('v2.0', "# Redesigned import\n")
    expect(legacy.review('v2.0')).to include('supersedes' => rejection)
    expect(legacy.store.read(rejection)).to eq(original)
    expect(legacy.resume).to include('phase' => 'design_review', 'action' => 'decide')
  end
end
