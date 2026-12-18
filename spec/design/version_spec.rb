# frozen_string_literal: true

require_relative '../../skills/cw/runtime/lib/comprehension_workflow/record_fields'
require_relative '../../skills/cw/runtime/lib/comprehension_workflow/design/version'

RSpec.describe ComprehensionWorkflow::Design::Version do
  describe '.valid?' do
    it 'accepts positive integer versions' do
      %w[v1 v2 v10].each do |version|
        expect(described_class.valid?(version)).to be(true)
      end
    end

    it 'rejects v0, legacy dotted versions, non-strings, or malformed versions' do
      ['v0', 'v1.0', 'v1.2', 'v0.1', '1', 'v1.0.0', 'v1.', nil, 1].each do |version|
        expect(described_class.valid?(version)).to be(false)
      end
    end
  end

  describe '.sort_key' do
    it 'orders integer versions numerically' do
      unsorted = %w[v10 v2 v1]
      expect(unsorted.sort_by { |v| described_class.sort_key(v) }).to eq(%w[v1 v2 v10])
    end
  end

  describe '.next_version' do
    it 'starts at v1 and increments integers' do
      expect(described_class.next_version(nil)).to eq('v1')
      expect(described_class.next_version('v1')).to eq('v2')
      expect(described_class.next_version('v9')).to eq('v10')
    end
  end
end
