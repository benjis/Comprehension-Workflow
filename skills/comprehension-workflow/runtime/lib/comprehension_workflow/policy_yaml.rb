# frozen_string_literal: true

require 'psych'

module ComprehensionWorkflow
  # A policy file could not be read, parsed, or validated.
  class PolicyError < StandardError; end

  # Reads plain YAML policy data while keeping source locations for diagnostics.
  class PolicyYaml
    # @param path [String] path to a policy configuration file
    # @param label [String] what the path should identify
    # @return [void]
    def self.check_path(path, label)
      raise PolicyError, "#{label} must be a nonempty String" unless path.is_a?(String) && !path.empty?
      unless path.encoding.ascii_compatible?
        raise PolicyError, "#{path.inspect}: expected an ASCII-compatible path encoding, got #{path.encoding}"
      end
      raise PolicyError, "#{path.inspect}: #{label.downcase} contains a NUL byte" if path.include?("\0")
    end

    def initialize(path)
      @path = path
      @scanner = Psych::ScalarScanner.new(Psych::ClassLoader::Restricted.new([], []))
    end

    # @return [Hash, Array, String, Numeric, Boolean, nil] decoded data to be checked against a policy schema
    def read
      bytes = read_file.force_encoding(Encoding::UTF_8)
      invalid('YAML', 'expected UTF-8 text') unless bytes.valid_encoding?

      documents = Psych.parse_stream(bytes, filename: @path).children
      invalid('YAML', 'expected exactly one YAML document') unless documents.length == 1

      decode(documents.first.root, 'root', 0)
    rescue Psych::SyntaxError => e
      invalid('YAML', e.message)
    rescue EncodingError, SystemCallError => e
      invalid('file', e.message)
    end

    private

    def read_file
      # Opening a named pipe for reading can wait for a writer unless it is nonblocking.
      File.open(@path, File::RDONLY | File::NONBLOCK) do |file|
        invalid('file', 'expected a regular file') unless file.stat.file?

        file.binmode.read
      end
    end

    def decode(node, field, depth)
      invalid(field, 'expected a YAML value') unless node
      invalid_node(node, 'YAML aliases are unsupported') if node.alias?
      invalid_node(node, 'YAML anchors are unsupported') if node.anchor
      invalid_node(node, 'explicit YAML tags are unsupported') if node.tag
      # A profile action is the deepest value allowed by the schema.
      invalid(field, 'unexpected nesting') if depth > 4

      case node
      when Psych::Nodes::Mapping then decode_mapping(node, field, depth)
      when Psych::Nodes::Sequence
        node.children.map.with_index { |item, index| decode(item, "#{field}[#{index}]", depth + 1) }
      when Psych::Nodes::Scalar then decode_scalar(node, field)
      end
    end

    def decode_mapping(node, field, depth)
      # Check keys before insertion so a repeated key cannot replace an earlier rule.
      node.children.each_slice(2).with_object({}) do |(key_node, value_node), mapping|
        invalid_node(key_node, 'mapping keys must be Strings') unless key_node.scalar?

        key = decode(key_node, field, depth)
        invalid_node(key_node, 'mapping keys must be Strings') unless key.is_a?(String)
        invalid_node(key_node, "duplicate mapping key #{key.inspect}") if mapping.key?(key)

        child = field == 'root' ? key : "#{field}.#{key}"
        mapping[key] = decode(value_node, child, depth + 1)
      end
    end

    def decode_scalar(node, field)
      node.quoted ? node.value : @scanner.tokenize(node.value)
    rescue Psych::DisallowedClass => e
      invalid(field, e.message)
    end

    def invalid_node(node, reason)
      raise PolicyError, "#{@path}:#{node.start_line + 1}: #{reason}"
    end

    def invalid(field, reason)
      raise PolicyError, "#{@path}: #{field}: #{reason}"
    end
  end
end
