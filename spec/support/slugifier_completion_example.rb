# frozen_string_literal: true

require_relative '../../lib/comprehension_workflow/completion_review'

# Builds a new code-aligned artifact next to a read-only historical project.
module SlugifierCompletionExample
  module_function

  TARGETS = File.expand_path('../fixtures/slugifier_review/code_aligned_targets.json', __dir__)

  # @param artifacts [ComprehensionWorkflow::Artifacts] completed Slugifier fixture
  # @return [Array<String, Hash>] sidecar JSON and validated presentation data
  def build(artifacts)
    store = artifacts.store
    checks = ComprehensionWorkflow::RecordChecks.new(store)
    completion = checks.check('completion.json')
    attempt, verification = completion.values_at('implementation', 'verification')
    record = checks.check(attempt)
    focus = ComprehensionWorkflow::FocusExchange.new(artifacts).read(*record.fetch('design').values_at('version',
                                                                                                       'sha256'))
    payload = document(attempt, verification, record, focus)
    bytes = "#{JSON.pretty_generate(payload)}\n"
    checked = ComprehensionWorkflow::CodeAlignedExplanation.new(store, attempt, record, focus, verification).read(bytes)
    gaps = checked.fetch('targets').filter_map { |target| target['gap'] }
    raise gaps.join("\n") unless gaps.empty?

    [bytes, checked]
  end

  def document(attempt, verification, record, focus)
    source = record.fetch('source')
    digests = source.fetch('files').to_h { |file| file.values_at('path', 'sha256') }
    {
      'schema_version' => 1, 'design' => record.fetch('design'), 'implementation' => attempt,
      'source_sha256' => ComprehensionWorkflow::PolicySnapshot.digest(source),
      'selection_sha256' => focus.dig('selection', 'record', 'selection_sha256'),
      'targets' => bind_targets(digests, verification)
    }
  end

  def bind_targets(digests, verification)
    JSON.parse(File.read(TARGETS)).each do |target|
      target.fetch('source_ranges').each { |range| range['sha256'] = digests.fetch(range.fetch('path')) }
      target.fetch('evidence').each do |item|
        item['record'] = verification if item.fetch('record') == 'final_verification'
      end
    end
  end

  # @param reviewed [Hash] code and evidence already checked against the attempt
  # @return [String] readable Markdown preview for reviewing the content contract
  def markdown(reviewed)
    sections = reviewed.fetch('targets').map { |target| markdown_target(target) }
    "# Slugifier v2.0 · Code-aligned implementation review\n\n#{sections.join("\n\n")}\n"
  end

  def markdown_target(target)
    lines = ["## #{target.fetch('target_id')} · #{target.fetch('title')}", target.fetch('design_text').strip]
    lines.concat(target.fetch('excerpts').map { |item| markdown_source(item) })
    lines << target.fetch('overview')
    lines.concat(target.fetch('notes').map { |note| "- Line #{note.fetch('line')}: #{note.fetch('text')}" })
    if target['example']
      steps = target.dig('example', 'steps').map { |step| "- #{step}" }
      lines << "Illustrative trace\n\n#{steps.join("\n")}"
    end
    lines << target.fetch('evidence').map { |item| "- `#{item.fetch('record')}` · #{item.fetch('id')}" }.join("\n")
    lines.join("\n\n")
  end

  def markdown_source(item)
    path, first, last, code = item.values_at('path', 'start_line', 'end_line', 'code')
    "`#{path}:#{first}–#{last}`\n\n```ruby\n#{code}```"
  end
end

if $PROGRAM_NAME == __FILE__
  project, destination = ARGV
  artifacts = ComprehensionWorkflow::Artifacts.new(project, 'slugifier-focus-dogfood')
  bytes, checked = SlugifierCompletionExample.build(artifacts)
  File.write(File.join(destination, 'slugifier-code-aligned.json'), bytes)
  File.write(File.join(destination, 'slugifier-code-aligned.md'), SlugifierCompletionExample.markdown(checked))
end
