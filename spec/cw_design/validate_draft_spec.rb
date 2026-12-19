# frozen_string_literal: true

require 'open3'
require 'tmpdir'
require_relative '../../skills/cw-design/scripts/validate_draft'

RSpec.describe CwDesign::DraftValidator do
  let(:script_path) { File.expand_path('../../skills/cw-design/scripts/validate_draft.rb', __dir__) }

  let(:valid_draft) do
    <<~MARKDOWN
      # Token Bucket Rate Limiter

      ## Goal & Scope

      Enforce per-API-key request quotas at the HTTP gateway.

      <details>
      <summary>Agent Guardrails: Out of Scope / Non-Goals (Not Required for Human Review)</summary>

      - Billing tier management is out of scope.

      </details>

      ## Usage

      ```sh
      limiter.allow?("key_123") # => true
      ```

      ## Sketch & Data

      ```ruby
      class RateLimiter
        # Responsibility: Check and consume one request token for an API key.
        # Input: api_key ("key_123")
        # Output: allowed boolean (true)
        def allow?(api_key)
      end
      ```

      ### Existing Touchpoints & Dependencies

      None — greenfield

      ## Rules & Edge Cases

      ### Core Invariants (Max 3–5)

      - A key with zero tokens must never be allowed.

      ### Product-Decision Edge Cases

      None — all externally observable edge cases are already locked by the spec.

      ## Assumptions & Trade-offs

      ### Assumptions

      None — all prerequisites are explicitly locked by the spec.

      ### One-Way Door Trade-offs

      None — all decisions in this slice are reversible and fully specified.
    MARKDOWN
  end

  def with_temp_draft(content)
    Dir.mktmpdir do |dir|
      path = File.join(dir, 'design.md')
      File.binwrite(path, content)
      yield(dir, path)
    end
  end

  it 'accepts a valid five-section draft and prints OK summary on exit 0' do
    with_temp_draft(valid_draft) do |dir, path|
      stdout, stderr, status = Open3.capture3('ruby', script_path, path, '--project', dir)
      expect(status.exitstatus).to eq(0)
      expect(stderr).not_to include('[cw-design:')
      expect(stdout).to include('[cw-design:validate] OK:')
      expect(stdout).to include('5 sections, 0 issues')
    end
  end

  it 'rejects missing, empty, invalid UTF-8, and H1-less drafts with exit 1' do
    Dir.mktmpdir do |dir|
      missing_path = File.join(dir, 'missing.md')
      _out, err, status = Open3.capture3('ruby', script_path, missing_path)
      expect(status.exitstatus).to eq(1)
      expect(err).to include('[cw-design:validate] FAILED')
      expect(err).not_to include('.rb:')

      empty_path = File.join(dir, 'empty.md')
      File.write(empty_path, "   \n")
      expect(described_class.new.validate(empty_path).ok).to eq(false)

      bad_utf8_path = File.join(dir, 'bad.md')
      File.binwrite(bad_utf8_path, "\xFF\xFE")
      expect(described_class.new.validate(bad_utf8_path).ok).to eq(false)

      no_h1_path = File.join(dir, 'noh1.md')
      File.write(no_h1_path, valid_draft.sub('# Token Bucket Rate Limiter', 'Not a heading'))
      result = described_class.new.validate(no_h1_path)
      expect(result.ok).to eq(false)
      expect(result.issues.map { |issue| issue[:message] }.join(' ')).to include('H1')
    end
  end

  it 'rejects missing, out-of-order, and extra top-level ## headings' do
    out_of_order = valid_draft.sub("## Usage\n", "## __TMP__\n")
                              .sub("## Sketch & Data\n", "## Usage\n")
                              .sub("## __TMP__\n", "## Sketch & Data\n")
    with_temp_draft(out_of_order) do |_dir, path|
      result = described_class.new.validate(path)
      expect(result.ok).to eq(false)
      expect(result.issues.map { |issue| issue[:message] }.join(' ')).to include('section')
    end

    extra_section = "#{valid_draft}\n## Extra Section\n\n- oops\n"
    with_temp_draft(extra_section) do |_dir, path|
      result = described_class.new.validate(path)
      expect(result.ok).to eq(false)
      expect(result.issues.map { |issue| issue[:message] }.join(' ')).to include('Extra Section')
    end
  end

  it 'rejects leftover {{...}} placeholders and bare abstract tokens in Sketch & Data' do
    with_placeholder = valid_draft.sub('Enforce per-API-key', '{{todo_scope}}')
    with_temp_draft(with_placeholder) do |_dir, path|
      result = described_class.new.validate(path)
      expect(result.ok).to eq(false)
      expect(result.issues.map { |issue| issue[:message] }.join(' ')).to include('{{todo_scope}}')
    end

    with_abstract = valid_draft.sub('api_key ("key_123")', '<input>')
    with_temp_draft(with_abstract) do |_dir, path|
      result = described_class.new.validate(path)
      expect(result.ok).to eq(false)
      expect(result.issues.map { |issue| issue[:message] }.join(' ')).to include('<input>')
    end
  end

  it 'rejects unbalanced <details> and <summary> tags outside fenced code blocks' do
    unbalanced = valid_draft.sub("</details>\n", '')
    with_temp_draft(unbalanced) do |_dir, path|
      result = described_class.new.validate(path)
      expect(result.ok).to eq(false)
      expect(result.issues.map { |issue| issue[:message] }.join(' ')).to include('<details>')
    end
  end

  it 'requires Existing Touchpoints & Dependencies and rejects empty required subsections' do
    missing_touchpoints = valid_draft.sub("### Existing Touchpoints & Dependencies\n\nNone — greenfield\n", '')
    with_temp_draft(missing_touchpoints) do |_dir, path|
      result = described_class.new.validate(path)
      expect(result.ok).to eq(false)
      expect(result.issues.map { |issue| issue[:message] }.join(' ')).to include('Existing Touchpoints & Dependencies')
    end

    empty_assumptions = valid_draft.sub('None — all prerequisites are explicitly locked by the spec.', '')
    with_temp_draft(empty_assumptions) do |_dir, path|
      result = described_class.new.validate(path)
      expect(result.ok).to eq(false)
      expect(result.issues.map { |issue| issue[:message] }.join(' ')).to include('Assumptions')
    end
  end

  it 'flags unsafe Mermaid node labels and reserved node IDs in flowchart/stateDiagram-v2 blocks' do
    unsafe_mermaid = valid_draft.sub(
      "### Existing Touchpoints & Dependencies\n",
      "```mermaid\nflowchart TD\n  end[Parser#run()]\n```\n\n### Existing Touchpoints & Dependencies\n"
    )
    with_temp_draft(unsafe_mermaid) do |_dir, path|
      result = described_class.new.validate(path)
      expect(result.ok).to eq(false)
      messages = result.issues.map { |issue| issue[:message] }.join(' ')
      expect(messages).to include('Mermaid')
    end
  end

  it 'ignores headings and tags inside fenced code blocks and enforces --project containment' do
    with_fenced = valid_draft.sub(
      "```sh\nlimiter.allow?(\"key_123\") # => true\n```",
      "```markdown\n## Fake Heading\n<details>\n```"
    )
    with_temp_draft(with_fenced) do |dir, path|
      expect(described_class.new.validate(path, project_root: dir).ok).to eq(true)
    end

    Dir.mktmpdir do |project_dir|
      Dir.mktmpdir do |other_dir|
        outside = File.join(other_dir, 'design.md')
        File.write(outside, valid_draft)
        _out, err, status = Open3.capture3('ruby', script_path, outside, '--project', project_dir)
        expect(status.exitstatus).to eq(1)
        expect(err).to include('outside project')
      end
    end
  end
end
