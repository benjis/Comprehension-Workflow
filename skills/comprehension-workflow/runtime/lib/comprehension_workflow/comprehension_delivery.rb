# frozen_string_literal: true

require_relative 'focus_exchange'
require_relative 'explanation_evidence'
require_relative 'code_aligned_explanation'
require_relative 'target_coverage'

module ComprehensionWorkflow
  # Reads independent engineering and explanation results for the exact candidate.
  class ComprehensionDelivery
    include RecordFields

    FIELDS = FocusContext::TARGET_FIELDS

    # @param artifacts [Artifacts] slice to inspect
    def initialize(artifacts)
      @store = artifacts.store
      @checks = RecordChecks.new(@store)
      @focus = FocusExchange.new(artifacts)
      @discoveries = ImplementationDiscoveries.new(artifacts)
    end

    # @param version [String] Approved Design version
    # @param digest [String] expected Approved Design SHA-256
    # @return [Hash] functional result, delivery status, and independently checked target outcomes
    def read(version, digest)
      focus = @focus.read(version, digest)
      design = focus.fetch('design')
      base = "versions/#{version}"
      approval = @checks.check("#{base}/decision.json")
      assert(approval['decision'] == 'approve' && approval['design'] == design, 'An Approved Design is required')
      path, report_path = candidate_paths(base, design)
      report = report_path && @checks.check(report_path)
      delivery = read_delivery(path, report_path, report, @discoveries.extend_focus(path, focus))
      { 'design' => design, 'implementation' => path, 'verification' => report_path,
        'functional_conformance' => functional_result(report, version),
        'comprehension_delivery' => delivery }
    end

    private

    def functional_result(report, version)
      return 'pending' unless report

      result = report.fetch('result')
      live = @store.versions.last == version && !@store.exist?('completion.json')
      return 'pending' if result == 'conformant' && live && !SourceIdentity.new(@store).current?(report.fetch('source'))

      result
    end

    def candidate_paths(base, design)
      if @store.exist?('completion.json')
        completed = @checks.check('completion.json')
        return completed.values_at('implementation', 'verification') if completed['design'] == design
      end

      current = @store.numbered("#{base}/implementation").last
      report = @store.numbered("#{base}/verification").reverse.find do |path|
        current && @store.record(path)['implementation'] == current
      end
      [current, report]
    end

    def read_delivery(path, report_path, report, focus)
      result = { 'focus_state' => focus.fetch('state'), 'artifact' => nil, 'targets' => [] }
      goals = focus['effective_focus']
      return result.merge('status' => 'no_valid_focus') unless goals

      implementation = path && @checks.check(path)
      evidence = ExplanationEvidence.new(@store, path, implementation, focus.fetch('selection'), goals) if path
      detail = explanation(evidence) if implementation&.key?('comprehension')
      detail = aligned_detail(path, report_path, implementation, focus, detail)
      checks = checked_targets(report, detail)
      coverage = TargetCoverage.new(@store, report_path, report, implementation, focus).read
      targets = goals.map do |target|
        delivery = assess_target(target, evidence, detail, checks)
        assessment = coverage[target.values_at(*FIELDS)]
        assessment ? delivery.merge('coverage' => assessment) : delivery
      end
      result.merge('status' => overall_status(targets), 'artifact' => detail&.fetch('artifact', nil),
                   'targets' => targets)
    end

    def aligned_detail(path, report_path, implementation, focus, detail)
      ref = implementation&.dig('comprehension', 'code_aligned')
      if !ref && focus['discovery_sha256'] && detail&.key?('artifact')
        return { 'error' => 'No code-aligned artifact binds the registered discoveries', 'status' => 'missing' }
      end
      return detail unless ref && detail&.key?('artifact')

      aligned = CodeAlignedExplanation.new(@store, path, implementation, focus, report_path).read_artifact(ref)
      detail.merge('aligned' => aligned)
    rescue ArtifactError => e
      { 'error' => e.message, 'status' => 'stale' }
    end

    def explanation(evidence)
      evidence.read
    rescue ExplanationEvidence::Missing => e
      { 'error' => e.message, 'status' => 'missing' }
    rescue ArtifactError => e
      { 'error' => e.message, 'status' => 'stale' }
    end

    def checked_targets(report, detail)
      result = { entries: {}, evidence_ids: [], passing_ids: [] }
      return result unless report && detail&.key?('artifact')

      review = report['comprehension_review']
      return result unless report.key?('comprehension_review')
      unless valid_check_reference?(review, detail)
        return result.merge(error: 'Independent explanation check has an invalid artifact or target reference')
      end

      aligned = detail['aligned']
      return result if aligned && review['code_aligned_sha256'] != aligned['sha256']

      result[:entries] = review['targets'].grep(Hash).group_by { |entry| entry.values_at(*FIELDS) }
      result[:evidence_ids] = (report.fetch('test_runs') + report.fetch('checks')).map { |entry| entry.fetch('id') }
      result[:passing_ids] = passing_evidence(report)
      result
    end

    def passing_evidence(report)
      checks = report.fetch('checks').select { |item| item['result'] == 'passed' }
      runs = report.fetch('test_runs').select { |item| EvidenceChecks.passing_run?(item) }
      (checks + runs).map { |item| item.fetch('id') }
    end

    def valid_check_reference?(review, detail)
      review.is_a?(Hash) && review['artifact_sha256'] == detail.dig('artifact',
                                                                    'sha256') && review['targets'].is_a?(Array)
    end

    def assess_target(target, evidence, detail, checks)
      level = target['level']
      return target.merge('status' => 'unselected') unless level
      return target.merge('status' => 'not_required') if level == 'agent_managed'
      return gap(target, 'missing', 'No explanation recorded for this attempt') unless detail
      return gap(target, detail.fetch('status'), detail['error']) if detail.key?('error')

      assess_mapping(target, evidence, detail, checks)
    rescue ArtifactError => e
      gap(target, 'stale', e.message)
    end

    def assess_mapping(target, evidence, detail, checks)
      key = target.values_at(*FIELDS)
      aligned = detail.dig('aligned', 'targets')&.find { |item| item.values_at(*FIELDS) == key }
      return gap(target, aligned.fetch('gap_status', 'stale'), aligned.fetch('gap')) if aligned&.key?('gap')

      entry = detail.fetch('entries')[key]
      return gap(target, 'missing', 'No section recorded for this Focus Target') unless entry

      evidence.check_target(entry, target, detail.fetch('sections'))
      mapped = target.merge(entry.slice('section', 'source_ranges', 'test_run_ids'))
      return gap(mapped, 'stale', checks[:error]) if checks[:error]

      report_target(mapped, checks.fetch(:entries).fetch(key, []), checks)
    end

    def report_target(mapped, matches, checks)
      return gap(mapped, 'unverified', 'No matching independent explanation check') unless matches.length == 1

      check = matches.first
      links = check.fetch('evidence_ids', [])
      unless links.is_a?(Array) && (links - checks.fetch(:evidence_ids)).empty? && check['level'] == mapped['level']
        return gap(mapped, 'stale', 'Independent explanation check references different evidence or depth')
      end
      return gap(mapped, 'unverified', check['note'] || 'Independent verifier did not confirm the explanation') unless
        check['result'] == 'passed'

      if mapped['target_type'] == ImplementationDiscoveries::TYPE &&
         !discovery_confirmation?(check, links, checks.fetch(:passing_ids))
        return gap(mapped, 'unverified', 'Discovery needs an independent review note and verification evidence')
      end

      mapped.merge('status' => 'delivered', 'evidence_ids' => links)
    end

    def discovery_confirmation?(check, links, passing_ids)
      note = check['note']
      note.is_a?(String) && !note.strip.empty? && links.intersect?(passing_ids)
    end

    def gap(target, status, reason)
      target.merge('status' => status, 'gap' => reason)
    end

    def overall_status(targets)
      statuses = targets.map { |target| target.fetch('status') }.uniq
      return 'not_required' if (statuses - ['not_required']).empty?
      return 'delivered' if (statuses - %w[delivered not_required]).empty?
      return 'partial' if statuses.include?('delivered') || statuses.intersect?(%w[unselected unverified])
      return 'stale' if statuses.include?('stale')

      'missing'
    end
  end
end
