# frozen_string_literal: true

require 'securerandom'
require 'socket'
require 'timeout'
require_relative 'unique_json_object'

module ComprehensionWorkflow
  # Transports one committed human response over a private loopback HTTP session.
  class OneShotReviewServer
    class RequestError < StandardError; end
    MAX_BODY = 1_048_576
    RESUME_HINT = 'If the Coding Agent does not continue automatically, return to your conversation and say ' \
                  '“Resume Comprehension Workflow”.'
    RESPONSES = {
      200 => 'OK', 400 => 'Bad Request', 403 => 'Forbidden', 404 => 'Not Found',
      405 => 'Method Not Allowed', 409 => 'Conflict', 500 => 'Internal Server Error'
    }.freeze
    # @param html [String] exact review page to serve
    # @param title [String] name printed with the private loopback URL
    # @yieldparam payload [Hash] submitted JSON
    # @yieldreturn [Array(String, Hash)] browser confirmation and saved record
    def initialize(html, title:, &commit)
      @html = html
      @title = title
      @commit = commit
    end

    # @param open_browser [Boolean] open the default browser
    # @return [Hash] committed response
    def run(open_browser: false)
      @path = "/review/#{SecureRandom.hex(32)}"
      TCPServer.open('127.0.0.1', 0) do |server|
        @host = "127.0.0.1:#{server.addr[1]}"
        @origin = "http://#{@host}"
        url = "#{@origin}#{@path}"
        warn "Waiting for #{@title} at #{url}"
        launch_browser(url) if open_browser
        loop do
          result = handle_connection(server.accept)
          return result if result
        end
      end
    end

    private

    def launch_browser(url)
      opener = RUBY_PLATFORM.include?('darwin') ? 'open' : 'xdg-open'
      return if system(opener, url, out: File::NULL)

      warn 'Open the review URL above in your browser.'
    end

    def handle_connection(client)
      request = Timeout.timeout(3) { read_request(client) }
      return unless request

      status, body, type, result = route(*request)
      respond(client, status, body, type)
      result
    rescue RequestError => e
      respond(client, 400, JSON.generate('message' => e.message))
      nil
    rescue Timeout::Error, IOError, SystemCallError
      result
    ensure
      client.close
    end

    def read_request(client)
      line = client.gets(4096)
      return unless line

      method, path, protocol = line.split
      require_request(line.end_with?("\r\n") && protocol == 'HTTP/1.1', 'Invalid HTTP request.')
      headers = read_headers(client)
      body = read_body(client, headers) if method == 'POST' && trusted_post?(path, headers)
      [method, path, headers, body]
    end

    def read_headers(client)
      headers = {}
      64.times do
        line = client.gets(8192)
        return headers if line == "\r\n"

        name, value = line.to_s.split(':', 2)
        key = name&.downcase
        require_request(line&.end_with?("\r\n") && value && name.match?(/\A[a-zA-Z0-9-]+\z/) && !headers.key?(key),
                        'Invalid HTTP headers.')
        headers[key] = value.strip
      end
      raise RequestError, 'Too many HTTP headers.'
    end

    def read_body(client, headers)
      length = Integer(headers['content-length'].to_s, 10, exception: false)
      require_request(!headers.key?('transfer-encoding') && length&.between?(1, MAX_BODY),
                      'The review submission is empty or too large.')
      body = client.read(length)
      require_request(body&.bytesize == length, 'Incomplete review submission.')
      body.force_encoding(Encoding::UTF_8)
      require_request(body.valid_encoding?, 'Review submission must be UTF-8.')
      body
    end

    def require_request(condition, message)
      raise RequestError, message unless condition
    end

    def trusted_post?(path, headers)
      path == @path && headers['host'] == @host && headers['origin'] == @origin &&
        headers['content-type'] == 'application/json'
    end

    def route(method, path, headers, body)
      return error(404, 'Review session not found.') unless path == @path && headers['host'] == @host
      return [200, @html, 'text/html; charset=utf-8'] if method == 'GET'
      return error(405, 'Use GET or POST for this review session.') unless method == 'POST'
      return error(403, 'Open the original review URL and submit from that page.') unless trusted_post?(path, headers)

      commit(body)
    end

    def commit(body)
      input = JSON.parse(body, object_class: UniqueJsonObject)
      message, result = @commit.call(input)
      [200, JSON.generate('message' => message), 'application/json', result]
    rescue JSON::ParserError, RequestError => e
      error(400, e.message)
    rescue ArtifactError => e
      error(409, e.message)
    rescue IOError, SystemCallError => e
      warn "Review persistence interrupted: #{e.message}"
      error(500, 'The review could not be saved. Retry this submission.')
    end

    def error(status, message)
      [status, JSON.generate('message' => message), 'application/json']
    end

    def respond(client, status, body, type = 'application/json')
      message = "HTTP/1.1 #{status} #{RESPONSES.fetch(status)}\r\n" \
                "Content-Type: #{type}\r\nCache-Control: no-store\r\nReferrer-Policy: no-referrer\r\n" \
                "X-Content-Type-Options: nosniff\r\nX-Frame-Options: DENY\r\n" \
                "Content-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n#{body}"
      Timeout.timeout(3) { client.write(message) }
    rescue Timeout::Error, IOError, SystemCallError
      # The Workflow commit still counts if the browser disconnects before receiving its response.
      nil
    end
  end
end
