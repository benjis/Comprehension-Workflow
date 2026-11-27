# frozen_string_literal: true

require 'tmpdir'
require 'timeout'
require 'yaml'
require_relative '../lib/comprehension_workflow/policy'

RSpec.describe ComprehensionWorkflow::Policy do
  let(:error) { ComprehensionWorkflow::PolicyError }
  let(:fixture) do
    <<~YAML
      version: 1
      levels: [agent_managed, summary, walkthrough]
      profiles:
        agent_managed:
          design: []
          implementation: []
          verification: [verify_contract]
          completion: []
        summary:
          design: [describe_behavior]
          implementation: []
          verification: [verify_contract]
          completion: []
        walkthrough:
          design: [explain_choice]
          implementation: []
          verification: [verify_contract]
          completion: [example_first, example_second]
      categories:
        project_logic:
          description: 退款规则
          level: walkthrough
    YAML
  end

  around do |example|
    Dir.mktmpdir('policy-spec') do |directory|
      @directory = directory
      @path = File.join(directory, 'policy.yml')
      example.run
    end
  end

  def load_yaml(bytes)
    File.binwrite(@path, bytes)
    described_class.load(@path)
  end

  def expect_invalid(bytes, location)
    expect { load_yaml(bytes) }.to raise_error(error) do |exception|
      expect(exception.message).to include(@path)
      expect(exception.message).to match(location)
    end
    expect(File.binread(@path)).to eq(bytes.b)
  end

  it 'loads bundled policy from outside the tool without touching slice artifacts' do
    Dir.chdir(@directory) do
      expect(described_class.load).to include('version' => 1, 'levels' => an_instance_of(Array),
                                              'profiles' => an_instance_of(Hash), 'categories' => an_instance_of(Hash))
      expect(Dir.children('.')).to be_empty
    end
  end

  it 'ships the full semantic category defaults with descriptions' do
    expected = {
      'agent_managed' => %w[data_access defensive_programming internal_refactoring observability_testing],
      'summary' => %w[public_interface schema_change schema_constraints error_recovery external_integration
                      runtime_deployment],
      'walkthrough' => %w[business_logic domain_state_transition data_transformation data_migration
                          security_authorization concurrency_reliability architecture_boundary complex_implementation]
    }
    categories = described_class.load.fetch('categories')
    expect(categories.transform_values { |entry| entry.fetch('level') }).to eq(
      expected.flat_map { |level, names| names.map { |name| [name, level] } }.to_h
    )
    expect(categories.values.map { |entry| entry.fetch('description') }).to all(match(/\S/))
  end

  it 'ships all ordered level profiles and their phase actions' do
    policy = described_class.load
    expect(policy.fetch('levels')).to eq(%w[agent_managed summary walkthrough])
    expect(policy.fetch('profiles')).to eq(
      'agent_managed' => {
        'design' => [], 'implementation' => [], 'verification' => %w[verify_contract], 'completion' => []
      },
      'summary' => {
        'design' => %w[describe_behavior], 'implementation' => %w[capture_implementation_approach capture_impact],
        'verification' => %w[verify_contract check_important_claims], 'completion' => %w[summarize_behavior]
      },
      'walkthrough' => {
        'design' => %w[explain_design_choice show_behavior_example],
        'implementation' => %w[capture_code_mapping capture_implementation_choice capture_rationale],
        'verification' => %w[verify_contract check_code_mapping reconcile_test_coverage],
        'completion' => %w[show_pseudocode_and_code explain_how_and_why show_behavior_example
                           report_verification_status]
      }
    )
  end

  it 'loads a complete explicit policy as data and reads the file on each call' do
    Dir.chdir(@directory) do
      File.write('policy.yml', fixture)
      expect(described_class.load('policy.yml')).to eq(YAML.safe_load(fixture))
      expect(File.read('policy.yml')).to eq(fixture)

      updated = fixture.sub('level: walkthrough', 'level: summary')
      File.write('policy.yml', updated)
      expect(described_class.load('policy.yml')).to eq(YAML.safe_load(updated))
    end
  end

  it 'reports input, filesystem, encoding and document failures' do
    ['', nil, 1].each do |invalid|
      expect { described_class.load(invalid) }.to raise_error(error, /nonempty String/i)
    end
    expect { described_class.load(@path) }.to raise_error(error, /#{Regexp.escape(@path)}.+/m)
    expect { described_class.load(@directory) }.to raise_error(error, /#{Regexp.escape(@directory)}.+/m)
    File.write(@path, fixture)
    incompatible = @path.encode(Encoding::UTF_16LE)
    expect { described_class.load(incompatible) }.to raise_error(error, /#{Regexp.escape(@path)}.*encoding/i)

    fifo = File.join(@directory, 'pipe.yml')
    system('mkfifo', fifo, exception: true)
    expect do
      Timeout.timeout(2) { described_class.load(fifo) }
    end.to raise_error(error, /#{Regexp.escape(fifo)}.*regular file/i)

    ['', "# comment only\n", "version: [\n", "#{fixture}\n---\nversion: 1\n"].each do |bytes|
      expect_invalid(bytes, /YAML|document/i)
    end
    expect_invalid("version: 1\n\xff".b, /UTF-8/i)
  end

  it 'rejects YAML constructs that obscure or replace policy data' do
    [
      ["version: &v 1\n", /anchor/i],
      ["version: *v\n", /alias/i],
      ["version: !!int 1\n", /tag/i],
      ["1: version\n", /string/i],
      ["version: 1\n'version': 1\n", /duplicate/i],
      [fixture.sub('level: walkthrough', "level: walkthrough\n    level: summary"), /duplicate/i]
    ].each do |bytes, message|
      expect_invalid(bytes, message)
    end
  end

  it 'validates the document keys, version and ordered levels' do
    expect_invalid('- version', /root/i)
    expect_invalid(fixture.sub("version: 1\n", ''), /version/)
    expect_invalid(fixture.sub('version: 1', 'version: 1.0'), /version/)
    expect_invalid(fixture.sub('version: 1', "version: '1'"), /version/)
    expect_invalid(fixture.sub('version: 1', 'version: 2'), /version/)
    expect_invalid("#{fixture}examples: []\n", /examples/)
    expect_invalid(fixture.sub('agent_managed, summary', 'summary, agent_managed'), /levels/)
    expect_invalid(fixture.sub('[verify_contract]', '[[verify_contract]]'), /profiles\.agent_managed\.verification/)
  end

  it 'validates exact profile keys, phase lists, action IDs and contract verification' do
    expect_invalid(fixture.sub('  summary:', '  unknown:'), /profiles.*(?:summary|unknown)/)
    expect_invalid(fixture.sub('    design: []', '    review: []'), /profiles\.agent_managed.*(?:design|review)/)
    expect_invalid(fixture.sub('    design: []', '    design: {}'), /profiles\.agent_managed\.design/)
    expect_invalid(fixture.sub('[describe_behavior]', '[describe_behavior, describe_behavior]'),
                   /profiles\.summary\.design/)
    expect_invalid(fixture.sub('[describe_behavior]', '[Describe-behavior]'), /profiles\.summary\.design/)
    expect_invalid(fixture.sub('[verify_contract]', '[]'), /profiles\.agent_managed\.verification.*verify_contract/)
  end

  it 'validates categories and reports exact fields before a corrected reload' do
    expect_invalid(fixture.sub(/categories:\n.*/m, "categories: {}\n"), /categories/)
    expect_invalid(fixture.sub('project_logic:', '1project:'), /categories\.1project/)
    expect_invalid(fixture.sub('description: 退款规则', "description: ' '"), /categories\.project_logic\.description/)
    expect_invalid(fixture.sub('description: 退款规则', 'description: 2026-11-26'),
                   /categories\.project_logic\.description/)
    expect_invalid(fixture.sub('description:', 'note:'), /categories\.project_logic.*(?:description|note)/)
    expect_invalid(fixture.sub('level: walkthrough', 'level: walkthroug'), /categories\.project_logic\.level/)
    File.write(@path, fixture)
    expect(described_class.load(@path)).to eq(YAML.safe_load(fixture))
  end
end
