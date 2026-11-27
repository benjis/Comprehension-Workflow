# frozen_string_literal: true

require 'cgi'

module ComprehensionWorkflow
  # Presents checked source lines without mixing teaching text into the source.
  class CompletionSource
    # @param excerpt [Hash] validated source path, exact bytes and original line bounds
    # @return [Array<String>] escaped or highlighted rows in original order
    def self.lines(excerpt)
      source = excerpt.fetch('code')
      plain = source.lines(chomp: true).map { |line| CGI.escapeHTML(line) }
      return plain unless rouge_available?

      lexer = Rouge::Lexer.guess(filename: File.basename(excerpt.fetch('path')), source:) { Rouge::Lexers::PlainText }
      tokens = lexer.new.lex(source).to_a
      return plain unless tokens.map(&:last).join == source

      highlighted = format_lines(tokens)
      highlighted.size == plain.size ? highlighted : plain
    end

    def self.format_lines(tokens)
      rows = []
      line = []
      formatter = Rouge::Formatters::HTML.new
      tokens.each do |token, text|
        text.each_line do |piece|
          line << [token, piece.chomp]
          next unless piece.end_with?("\n")

          rows << formatter.format(line)
          line = []
        end
      end
      rows << formatter.format(line) unless line.empty?
      rows
    end

    def self.rouge_available?
      return @rouge_available if defined?(@rouge_available)

      require 'rouge'
      @rouge_available = true
    rescue LoadError
      # Standalone CLI installations can read source before Rouge is installed.
      @rouge_available = false
    end

    private_class_method :format_lines, :rouge_available?
  end
end
