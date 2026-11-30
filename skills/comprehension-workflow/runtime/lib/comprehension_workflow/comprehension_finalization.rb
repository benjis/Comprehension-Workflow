# frozen_string_literal: true

require_relative 'code_aligned_explanation'

module ComprehensionWorkflow
  # Freezes captured teaching content against the candidate source, preserving explicit gaps.
  class ComprehensionFinalization
    FIELDS = CodeAlignedExplanation::FIELDS

    # @param store [ArtifactStore] slice already locked for candidate publication
    # @param path [String] finalizing Attempt path
    # @param candidate [Hash] proposed ready Attempt
    # @param focus [Hash] checked Focus Selection
    def initialize(store, path, candidate, focus)
      @store = store
      @path = path
      @candidate = candidate
      @focus = focus
      @selection = focus.fetch('selection')
    end

    # @param rows [Array<Hash>] reconciled capture progress
    # @return [Hash] candidate with the final code-aligned and compatible Markdown artifacts
    def attach(rows)
      document = final_document(rows)
      entries = document.fetch('targets')
      mapping = {
        'implementation' => @path, 'source_sha256' => document.fetch('source_sha256'),
        'selection' => { 'path' => @selection.fetch('path'), 'sha256' => selection_digest },
        'artifact' => save('explanation', 'md', markdown(entries)),
        'code_aligned' => save('code-aligned', 'json', json(document)),
        'targets' => entries.map { |entry| markdown_target(entry) },
        'capture' => { 'revisions' => rows.filter_map { |row| row['capture'] }, 'gaps' => document.fetch('gaps') }
      }
      @candidate.merge('comprehension' => mapping)
    end

    private

    def final_document(rows)
      document = {
        'schema_version' => 1, 'implementation' => @path, 'design' => @focus.fetch('design'),
        'source_sha256' => PolicySnapshot.digest(@candidate.fetch('source')),
        'selection_sha256' => selection_digest, 'targets' => captured_entries(rows),
        'gaps' => rows.filter_map { |row| gap(row) if row.key?('gap') }
      }
      document.merge!(@focus.slice('discovery_sha256'))
      checked = CodeAlignedExplanation.new(@store, @path, @candidate, @focus, nil).read(json(document))
      rejected = checked.fetch('targets').filter_map { |row| gap(row) if row.key?('gap') }
      document['targets'].reject! { |entry| rejected.any? { |row| row.values_at(*FIELDS) == entry.values_at(*FIELDS) } }
      document['gaps'] = rejected
      document
    end

    def captured_entries(rows)
      rows.filter_map do |row|
        next unless row.fetch('status') == 'current'

        entry = row.fetch('entry').slice(*FIELDS, 'level', 'source_ranges', 'overview', 'notes', 'example', 'evidence')
        references = entry['evidence']
        entry['evidence'] = default_evidence if !entry.key?('evidence') || references == []
        entry
      end
    end

    def default_evidence
      @candidate.fetch('test_runs').map { |run| { 'record' => @path, 'id' => run.fetch('id') } }
    end

    def gap(row)
      status = (row['gap_status'] || row['status']) == 'missing' ? 'missing' : 'stale'
      row.slice(*FIELDS).merge('reason' => row.fetch('gap'), 'status' => status)
    end

    def json(document) = "#{JSON.pretty_generate(document)}\n"

    def selection_digest = @selection.dig('record', 'selection_sha256')

    def section(entry) = entry.fetch('target_id').downcase

    def markdown_target(entry)
      runs = entry.fetch('evidence').filter_map { |ref| ref['id'] if ref['record'] == @path }
      entry.slice(*FIELDS, 'level', 'source_ranges').merge('section' => section(entry), 'test_run_ids' => runs.uniq)
    end

    def markdown(entries)
      sections = entries.map do |entry|
        notes = entry.fetch('notes').map do |note|
          "- #{note.fetch('path')}:#{note.fetch('line')} #{note.fetch('text')}"
        end
        ["## #{section(entry)}", entry.fetch('overview'), *notes].join("\n\n")
      end
      "#{(['# Implementation explanation'] + sections).join("\n\n")}\n"
    end

    def save(name, extension, bytes)
      sha = Digest::SHA256.hexdigest(bytes)
      path = "#{@path.delete_suffix('.json')}/#{name}-#{sha}.#{extension}"
      @store.save(path, bytes)
      { 'path' => path, 'sha256' => sha }
    end
  end
end
