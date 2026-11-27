# frozen_string_literal: true

require_relative 'policy_yaml'

module ComprehensionWorkflow
  # Loads policy data independently of any implementation slice.
  class Policy
    DEFAULT_PATH = File.expand_path('../../config/comprehension-policy.yml', __dir__).freeze
    EXAMPLES_PATH = File.expand_path('../../config/comprehension-policy-examples.yml', __dir__).freeze
    PROJECT_OVERRIDE_PATH = '.comprehension-workflow/comprehension-policy.yml'
    LEVELS = %w[agent_managed summary walkthrough].freeze
    PHASES = %w[design implementation verification completion].freeze
    ROOT_KEYS = %w[version levels profiles categories].freeze
    CATEGORY_KEYS = %w[description level].freeze
    EXAMPLE_KEYS = %w[language behavior reason category].freeze
    IDENTIFIER = /\A[a-z][a-z0-9_]*\z/

    # @param path [String] path to a complete UTF-8 policy file
    # @return [Hash] validated policy data with string keys
    # @raise [PolicyError] if the path or document is invalid
    def self.load(path = DEFAULT_PATH)
      PolicyYaml.check_path(path, 'Policy path')
      new(path).read
    end

    # @param project_root [String] existing target project directory
    # @return [Hash] default policy with project changes and resolved example levels
    # @raise [PolicyError] if the project directory or a configuration file is invalid
    def self.load_for_project(project_root)
      path = File.join(project_directory(project_root), PROJECT_OVERRIDE_PATH)
      defaults = load
      examples = new(EXAMPLES_PATH).read_examples(defaults.fetch('categories'))
      new(path).apply_overrides(defaults, examples)
    end

    # @param policy [Hash] saved effective version 1 policy data
    # @param location [String] record location for diagnostics
    # @return [Hash] validated effective policy, with no configuration files consulted
    def self.validate_effective(policy, location)
      new(location).validate_effective(policy)
    end

    def self.project_directory(path)
      PolicyYaml.check_path(path, 'Project root')
      resolved = File.realpath(path)
      raise PolicyError, "#{path}: project root must be a directory" unless File.directory?(resolved)

      resolved
    rescue EncodingError, SystemCallError => e
      raise PolicyError, "#{path}: project root: #{e.message}"
    end

    private_class_method :new, :project_directory

    def initialize(path)
      @path = path
    end

    # @return [Hash] the checked complete B1 policy
    def read
      policy = read_versioned(ROOT_KEYS)
      validate_base(policy)
      policy
    end

    # @param policy [Hash] saved effective version 1 policy data
    # @return [Hash] validated policy
    def validate_effective(policy)
      check_keys(policy, ROOT_KEYS + ['examples'], 'root')
      check_version(policy)
      validate_base(policy)
      categories = policy.fetch('categories')
      examples = policy.fetch('examples')
      check_mapping(examples, 'examples')
      examples.each do |id, entry|
        field = entry_field('examples', id)
        validate_example(entry, field, categories, optional: %w[framework level])
        check_level(entry['level'], "#{field}.level")
      end
      policy
    end

    # @param categories [Hash] validated categories from the bundled policy
    # @return [Hash] the checked examples keyed by ID
    def read_examples(categories)
      examples = read_versioned(%w[version examples]).fetch('examples')
      check_mapping(examples, 'examples')
      examples.each do |id, entry|
        field = entry_field('examples', id)
        validate_example(entry, field, categories, optional: %w[framework])
      end
      examples
    end

    # @param defaults [Hash] bundled policy
    # @param examples [Hash] bundled examples
    # @return [Hash] the merged project policy with resolved example levels
    def apply_overrides(defaults, examples)
      changes = overrides
      category_changes = changes.fetch('categories', {})
      categories = merge_entries(defaults.fetch('categories'), category_changes, 'categories') do |entry, field|
        validate_category(entry, field)
      end
      examples = merge_entries(examples, changes.fetch('examples', {}), 'examples') do |entry, field|
        validate_example(entry, field, categories, optional: %w[framework level])
      end

      resolved = examples.transform_values do |entry|
        level = entry.fetch('level') { categories.fetch(entry.fetch('category')).fetch('level') }
        entry.merge('level' => level)
      end
      defaults.merge('categories' => categories, 'examples' => resolved)
    end

    private

    def overrides
      # lstat distinguishes a missing entry from a present link whose target is unavailable.
      File.lstat(@path)
      read_versioned(%w[version], optional: %w[categories examples])
    rescue Errno::ENOENT
      {}
    rescue EncodingError, SystemCallError => e
      invalid('file', e.message)
    end

    def read_versioned(required, optional: [])
      document = PolicyYaml.new(@path).read
      check_keys(document, required, 'root', optional: optional)
      check_version(document)

      document
    end

    def check_version(document)
      invalid('version', 'expected the integer 1') unless document.fetch('version').eql?(1)
    end

    def validate_base(policy)
      invalid('levels', "expected #{LEVELS.join(', ')} in order") unless policy.fetch('levels') == LEVELS

      validate_profiles(policy.fetch('profiles'))
      validate_categories(policy.fetch('categories'))
    end

    def merge_entries(defaults, changes, section)
      check_mapping(changes, section)
      defaults.merge(changes.to_h do |id, patch|
        field = entry_field(section, id)
        check_mapping(patch, field)
        invalid(field, 'expected at least one override field') if patch.empty?

        entry = defaults.fetch(id, {}).merge(patch)
        yield entry, field
        [id, entry]
      end)
    end

    def validate_example(entry, field, categories, optional:)
      check_keys(entry, EXAMPLE_KEYS, field, optional: optional)
      %w[language behavior reason framework].each do |key|
        check_text(entry.fetch(key), "#{field}.#{key}") if entry.key?(key)
      end
      category = entry.fetch('category')
      invalid("#{field}.category", "unknown category #{category.inspect}") unless categories.key?(category)
      check_level(entry.fetch('level'), "#{field}.level") if entry.key?('level')
    end

    def validate_profiles(profiles)
      check_keys(profiles, LEVELS, 'profiles')
      profiles.each do |level, phases|
        field = "profiles.#{level}"
        check_keys(phases, PHASES, field)
        phases.each { |phase, actions| validate_actions(actions, phase, "#{field}.#{phase}") }
      end
    end

    def validate_actions(actions, phase, field)
      unless actions.is_a?(Array) && actions.all? { |action| identifier?(action) }
        invalid(field, 'expected a list of action IDs in lowercase ASCII letters, digits, and underscores')
      end
      invalid(field, 'action IDs must be unique') if actions.uniq != actions
      return unless phase == 'verification' && !actions.include?('verify_contract')

      invalid(field, 'must include verify_contract')
    end

    def validate_categories(categories)
      invalid('categories', 'expected a nonempty mapping') unless categories.is_a?(Hash) && !categories.empty?

      categories.each { |id, entry| validate_category(entry, entry_field('categories', id)) }
    end

    def validate_category(entry, field)
      check_keys(entry, CATEGORY_KEYS, field)
      check_text(entry.fetch('description'), "#{field}.description")
      check_level(entry.fetch('level'), "#{field}.level")
    end

    def check_level(level, field)
      invalid(field, "expected one of #{LEVELS.join(', ')}") unless LEVELS.include?(level)
    end

    def check_text(value, field)
      invalid(field, 'expected a nonblank String') unless value.is_a?(String) && value.match?(/[^[:space:]]/)
    end

    def check_keys(mapping, required, field, optional: [])
      check_mapping(mapping, field)
      missing = required - mapping.keys
      unknown = mapping.keys - required - optional
      invalid(field, "missing keys: #{missing.join(', ')}") if missing.any?
      invalid(field, "unknown keys: #{unknown.join(', ')}") if unknown.any?
    end

    def check_mapping(value, field)
      invalid(field, 'expected a mapping') unless value.is_a?(Hash)
    end

    def entry_field(section, id)
      field = "#{section}.#{id}"
      invalid(field, 'expected an ID starting with a lowercase ASCII letter') unless identifier?(id)

      field
    end

    def identifier?(value)
      value.is_a?(String) && IDENTIFIER.match?(value)
    end

    def invalid(field, reason)
      raise PolicyError, "#{@path}: #{field}: #{reason}"
    end
  end
end
