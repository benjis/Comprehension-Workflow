# frozen_string_literal: true

require 'digest'
require 'json'
require 'open3'
require 'tmpdir'
require_relative '../../skills/cw-design/scripts/approve_design'

RSpec.describe CwDesign::DesignApprover do
  let(:script_path) { File.expand_path('../../skills/cw-design/scripts/approve_design.rb', __dir__) }

  let(:valid_draft) do
    <<~MARKDOWN
      # Token Bucket Rate Limiter

      ## Goal & Scope

      Enforce per-API-key request quotas at the HTTP gateway.

      ## Usage

      ```sh
      limiter.allow?("key_123") # => true
      ```

      ## Sketch & Data

      ```ruby
      class RateLimiter
        # Responsibility: Check and consume one request token.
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

  def setup_project(content)
    Dir.mktmpdir do |dir|
      slice_dir = File.join(dir, '.cw', 'slices', 'rate-limiter')
      FileUtils.mkdir_p(slice_dir)
      draft_path = File.join(slice_dir, 'design.md')
      File.binwrite(draft_path, content)
      yield(dir, draft_path)
    end
  end

  it 'validates, hashes on-disk bytes, extracts H1 title, and writes .cw/state.json atomically' do
    setup_project(valid_draft) do |dir, draft_path|
      stdout, stderr, status = Open3.capture3(
        'ruby', script_path,
        '--project', dir,
        '--slice', 'rate-limiter',
        '--draft', '.cw/slices/rate-limiter/design.md',
        '--goal', 'Enforce per-API-key request quotas at the HTTP gateway.'
      )
      expect(status.exitstatus).to eq(0)
      expect(stderr).not_to include('[cw-design:')

      record = JSON.parse(stdout)
      expect(record['slice_id']).to eq('rate-limiter')
      expect(record['title']).to eq('Token Bucket Rate Limiter')
      expect(record['goal']).to eq('Enforce per-API-key request quotas at the HTTP gateway.')
      expect(record['status']).to eq('design_approved')
      expect(record.dig('design', 'path')).to eq('.cw/slices/rate-limiter/design.md')
      expect(record.dig('design', 'sha256')).to eq(Digest::SHA256.hexdigest(File.binread(draft_path)))
      expect(record.dig('design', 'revision')).to eq(1)
      expect(record.dig('design', 'human_response')).to eq('Approved')

      state = JSON.parse(File.read(File.join(dir, '.cw', 'state.json')))
      expect(state['schema_version']).to eq(1)
      expect(state['active_slice']).to eq('rate-limiter')
      expect(state.dig('slices', 'rate-limiter')).to eq(record)
    end
  end

  it 'refuses invalid drafts and invalid CLI inputs without writing .cw/state.json' do
    setup_project(valid_draft.sub('None — greenfield', '{{placeholder}}')) do |dir, _draft_path|
      _out, err, status = Open3.capture3(
        'ruby', script_path,
        '--project', dir,
        '--slice', 'rate-limiter',
        '--draft', '.cw/slices/rate-limiter/design.md',
        '--goal', 'Goal'
      )
      expect(status.exitstatus).to eq(1)
      expect(err).to include('[cw-design:approve] FAILED')
      expect(File.exist?(File.join(dir, '.cw', 'state.json'))).to eq(false)

      _out, bad_slice_err, bad_slice_status = Open3.capture3(
        'ruby', script_path,
        '--project', dir,
        '--slice', 'Bad_Slice!',
        '--draft', '.cw/slices/rate-limiter/design.md',
        '--goal', 'Goal'
      )
      expect(bad_slice_status.exitstatus).to eq(1)
      expect(bad_slice_err).to include('slice')
    end
  end

  it 'enforces idempotent approval, lock conflicts, and --supersede revision bumps' do
    setup_project(valid_draft) do |dir, draft_path|
      args = [
        '--project', dir,
        '--slice', 'rate-limiter',
        '--draft', '.cw/slices/rate-limiter/design.md',
        '--goal', 'Enforce per-API-key request quotas.'
      ]
      first_out, _err, first_status = Open3.capture3('ruby', script_path, *args)
      expect(first_status.exitstatus).to eq(0)
      first = JSON.parse(first_out)

      idem_out, _err, idem_status = Open3.capture3('ruby', script_path, *args)
      expect(idem_status.exitstatus).to eq(0)
      expect(JSON.parse(idem_out).dig('design', 'approved_at')).to eq(first.dig('design', 'approved_at'))

      _out, same_sup_err, same_sup_status = Open3.capture3('ruby', script_path, *args, '--supersede')
      expect(same_sup_status.exitstatus).to eq(1)
      expect(same_sup_err).to include('unchanged')

      File.binwrite(draft_path, valid_draft.sub('request token', 'rate-limit token'))
      _out, conflict_err, conflict_status = Open3.capture3('ruby', script_path, *args)
      expect(conflict_status.exitstatus).to eq(1)
      expect(conflict_err).to include('--supersede')

      sup_out, _err, sup_status = Open3.capture3('ruby', script_path, *args, '--supersede', '--response', 'LGTM v2')
      expect(sup_status.exitstatus).to eq(0)
      sup = JSON.parse(sup_out)
      expect(sup.dig('design', 'revision')).to eq(2)
      expect(sup.dig('design', 'human_response')).to eq('LGTM v2')
      expect(sup.dig('design', 'sha256')).not_to eq(first.dig('design', 'sha256'))
    end
  end

  it 'preserves other slices and unknown sibling keys in .cw/state.json' do
    setup_project(valid_draft) do |dir, draft_path|
      state_path = File.join(dir, '.cw', 'state.json')
      existing = {
        'schema_version' => 1,
        'active_slice' => 'other-slice',
        'slices' => {
          'other-slice' => { 'slice_id' => 'other-slice', 'status' => 'design_approved' },
          'rate-limiter' => {
            'slice_id' => 'rate-limiter',
            'branch' => 'feat/rate-limiter',
            'status' => 'design_approved',
            'design' => {
              'path' => '.cw/slices/rate-limiter/design.md',
              'sha256' => '0' * 64,
              'revision' => 1,
              'approved_at' => '2026-12-20T00:00:00Z',
              'human_response' => 'Approved'
            }
          }
        }
      }
      File.write(state_path, JSON.pretty_generate(existing))

      _out, _err, status = Open3.capture3(
        'ruby', script_path,
        '--project', dir,
        '--slice', 'rate-limiter',
        '--draft', draft_path,
        '--goal', 'Updated goal.',
        '--supersede'
      )
      expect(status.exitstatus).to eq(0)

      updated = JSON.parse(File.read(state_path))
      expect(updated.dig('slices', 'other-slice', 'slice_id')).to eq('other-slice')
      expect(updated.dig('slices', 'rate-limiter', 'branch')).to eq('feat/rate-limiter')
      expect(updated.dig('slices', 'rate-limiter', 'design', 'revision')).to eq(2)
    end
  end

  it 'fails cleanly without overwriting malformed or non-object .cw/state.json' do
    setup_project(valid_draft) do |dir, _draft_path|
      state_path = File.join(dir, '.cw', 'state.json')
      File.write(state_path, '{not json')
      _out, err, status = Open3.capture3(
        'ruby', script_path,
        '--project', dir,
        '--slice', 'rate-limiter',
        '--draft', '.cw/slices/rate-limiter/design.md',
        '--goal', 'Goal'
      )
      expect(status.exitstatus).to eq(1)
      expect(err).to include('state.json')
      expect(File.read(state_path)).to eq('{not json')

      File.write(state_path, '[]')
      _out, arr_err, arr_status = Open3.capture3(
        'ruby', script_path,
        '--project', dir,
        '--slice', 'rate-limiter',
        '--draft', '.cw/slices/rate-limiter/design.md',
        '--goal', 'Goal'
      )
      expect(arr_status.exitstatus).to eq(1)
      expect(arr_err).to include('state.json')
      expect(File.read(state_path)).to eq('[]')
    end
  end
end
