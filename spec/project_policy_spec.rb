# frozen_string_literal: true

require 'fileutils'
require 'tmpdir'
require_relative '../lib/comprehension_workflow/policy'

RSpec.describe ComprehensionWorkflow::Policy do
  let(:error) { ComprehensionWorkflow::PolicyError }
  let(:root) { File.join(@workspace, 'target') }
  let(:config) { File.join(root, '.comprehension-workflow', 'comprehension-policy.yml') }

  around do |example|
    Dir.mktmpdir('project-policy-spec') do |workspace|
      @workspace = workspace
      example.run
    end
  end

  before { FileUtils.mkdir_p(root) }

  def override(yaml, path: config)
    FileUtils.mkdir_p(File.dirname(path))
    File.binwrite(path, yaml)
  end

  def project_policy
    described_class.load_for_project(root)
  end

  def example_level(policy, id = 'rails_model_validation')
    policy.fetch('examples').fetch(id).fetch('level')
  end

  it 'loads for the explicit project root and handles an absent override' do
    expect(example_level(project_policy)).to eq('summary')
    override("version: 1\nexamples: {rails_model_validation: {level: walkthrough}}\n")
    nested = File.join(root, 'app', 'models')
    override("version: 1\n", path: File.join(nested, '.comprehension-workflow', 'comprehension-policy.yml'))
    Dir.chdir(nested) do
      expect(example_level(project_policy)).to eq('walkthrough')
      expect(example_level(described_class.load_for_project('../..'))).to eq('walkthrough')
    end
    Dir.chdir(@workspace) do
      expect(example_level(described_class.load_for_project('target'))).to eq('walkthrough')
    end
  end

  it 'loads the six packaged examples with semantic context and resolved defaults' do
    examples = project_policy.fetch('examples')
    expect(examples.transform_values { |data| data.values_at('category', 'level') }).to eq(
      'ruby_argument_type_check' => %w[defensive_programming agent_managed],
      'rails_model_validation' => %w[schema_constraints summary],
      'rails_refund_limit' => %w[business_logic walkthrough],
      'rails_add_column' => %w[schema_change summary],
      'rails_data_backfill' => %w[data_migration walkthrough],
      'ruby_dynamic_dispatch' => %w[complex_implementation walkthrough]
    )
    expect(examples.values).to all(include('language' => 'Ruby', 'behavior' => match(/\S/), 'reason' => match(/\S/)))
    expect(examples.fetch('ruby_argument_type_check')).not_to have_key('framework')
    expect(examples.fetch('rails_model_validation')).to include('framework' => 'Rails', 'behavior' => match(/email/i))
    expect(examples.fetch('rails_refund_limit').fetch('behavior')).to match(/refund/i)
  end

  it 'merges individual fields and gives an example level precedence over its category' do
    defaults = project_policy
    override(<<~YAML)
      version: 1
      categories:
        schema_constraints: {level: agent_managed}
        schema_change: {level: walkthrough}
      examples:
        rails_model_validation:
          level: walkthrough
          reason: The validation determines account migration eligibility.
    YAML

    policy = project_policy
    expect(policy.dig('categories', 'schema_constraints')).to eq(
      defaults.dig('categories', 'schema_constraints').merge('level' => 'agent_managed')
    )
    expect(policy.dig('examples', 'rails_model_validation')).to eq(
      defaults.dig('examples', 'rails_model_validation').merge(
        'level' => 'walkthrough', 'reason' => 'The validation determines account migration eligibility.'
      )
    )
    expect(example_level(policy, 'rails_add_column')).to eq('walkthrough')
    expect(policy.dig('examples', 'ruby_dynamic_dispatch')).to eq(defaults.dig('examples', 'ruby_dynamic_dispatch'))
  end

  it 'adds project entries and resolves reclassified examples against merged categories' do
    override(<<~YAML)
      version: 1
      examples:
        rails_model_validation: {category: business_logic}
        inventory_movement:
          language: Go
          behavior: Moving stock between two warehouses records the remaining quantity.
          reason: Quantity errors affect fulfillment.
          category: inventory_control
      categories:
        inventory_control:
          description: Rules for inventory availability.
          level: summary
    YAML

    policy = project_policy
    expect(policy.dig('categories', 'inventory_control')).to include('level' => 'summary')
    expect(policy.dig('examples', 'inventory_movement')).to include('language' => 'Go', 'level' => 'summary')
    expect(policy.dig('examples', 'inventory_movement')).not_to have_key('framework')
    expect(policy.dig('examples', 'rails_model_validation')).to include(
      'category' => 'business_logic', 'level' => 'walkthrough', 'framework' => 'Rails'
    )
  end

  it 'rejects malformed override schema with the responsible file and field' do
    [
      ['', /YAML/],
      ["version: '1'\n", /version/],
      ["version: 2\n", /version/],
      ["version: 1\nprofiles: {}\n", /profiles/],
      ["version: 1\nexamples: []\n", /examples/],
      ["version: 1\ncategories: null\n", /categories/],
      ["version: 1\nexamples: {rails_model_validation: {}}\n", /examples\.rails_model_validation/],
      ["version: 1\nexamples: {rails_model_validation: {level: null}}\n", /examples\.rails_model_validation\.level/],
      ["version: 1\nexamples: {rails_model_validation: {level: review}}\n", /examples\.rails_model_validation\.level/],
      ["version: 1\nexamples: {rails_model_validation: {regex: applies}}\n", /examples\.rails_model_validation.*regex/],
      ["version: 1\nexamples: {rails_model_validation: {reason: ' '}}\n", /examples\.rails_model_validation\.reason/],
      ["version: 1\nexamples: {rails_model_validation: {category: typo}}\n",
       /examples\.rails_model_validation\.category/],
      ["version: 1\nexamples: {new_example: {level: summary}}\n", /examples\.new_example.*language/],
      ["version: 1\nexamples: {New: {level: summary}}\n", /examples\.New/],
      ["version: 1\ncategories: {new_category: {level: summary}}\n", /categories\.new_category.*description/],
      ["version: 1\ncategories: {business_logic: {level: detailed}}\n", /categories\.business_logic\.level/]
    ].each do |yaml, diagnostic|
      override(yaml)
      expect { project_policy }.to raise_error(error) do |exception|
        expect(exception.message).to include(config)
        expect(exception.message).to match(diagnostic)
      end
    end
  end

  it 'uses the B1 YAML restrictions and reports root and file failures' do
    [nil, '', File.join(@workspace, 'missing'), root.encode(Encoding::UTF_16LE)].each do |input|
      expect { described_class.load_for_project(input) }.to raise_error(error)
    end
    FileUtils.mkdir_p(config)
    expect { project_policy }.to raise_error(error, /#{Regexp.escape(config)}/)
    Dir.rmdir(config)
    File.symlink(File.join(@workspace, 'missing.yml'), config)
    expect { project_policy }.to raise_error(error, /#{Regexp.escape(config)}/)
    File.unlink(config)

    [
      ["version: 1\nversion: 1\n", /duplicate/],
      ["version: &v 1\n", /anchor/],
      ["version: *v\n", /alias/],
      ["version: !!int 1\n", /tag/],
      ["1: version\n", /String/],
      ["version: [\n", /YAML/],
      ["version: 1\n---\nversion: 1\n", /one YAML document/]
    ].each do |yaml, diagnosis|
      override(yaml)
      expect { project_policy }.to raise_error(error, /#{Regexp.escape(config)}.*#{diagnosis.source}/m)
    end

    override("version: 1\n")
    expect { described_class.load_for_project(config) }.to raise_error(error, /directory/)

    bundled = File.join(@workspace, 'unavailable-bundled.yml')
    stub_const('ComprehensionWorkflow::Policy::EXAMPLES_PATH', bundled)
    expect { project_policy }.to raise_error(error, /#{Regexp.escape(bundled)}/)
    File.write(bundled, <<~YAML)
      version: 1
      examples:
        invalid_example:
          language: Ruby
          behavior: An example of sample data.
          reason: The category below must be declared.
          category: unknown
    YAML
    expect { project_policy }.to raise_error(error, /#{Regexp.escape(bundled)}.*examples\.invalid_example\.category/)
  end

  it 'reloads isolated project data without changing files or executing examples' do
    default = project_policy
    marker = File.join(root, 'ran')
    behavior = "File.write(#{marker.inspect}, 'ran')"
    yaml = <<~YAML
      version: 1
      examples:
        rails_model_validation:
          behavior: #{behavior.inspect}
          level: walkthrough
    YAML
    override(yaml)

    overridden = project_policy
    expect(overridden.dig('examples', 'rails_model_validation', 'behavior')).to eq(behavior)
    expect(example_level(overridden)).to eq('walkthrough')
    expect(described_class.load_for_project(@workspace)).to eq(default)
    expect(File).not_to exist(marker)
    expect(File.read(config)).to eq(yaml)
    expect(Dir.children(File.dirname(config))).to eq(['comprehension-policy.yml'])

    override("version: 1\ncategories: {}\nexamples: {}\n")
    expect(project_policy).to eq(default)
    override("version: 1\n")
    expect(project_policy).to eq(default)
  end

  it 'preserves the complete B1 loader and retains its version and profiles' do
    base = described_class.load
    expect(base.keys).to contain_exactly('version', 'levels', 'profiles', 'categories')
    override("version: 1\n")
    expect { described_class.load(config) }.to raise_error(error, /missing keys/)
    expect(project_policy.slice(*base.keys)).to eq(base)
  end
end
