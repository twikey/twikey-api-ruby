# frozen_string_literal: true

require "json"
require "net/http"
require "openssl"
require "uri"

module Twikey
  # HTTP and session handling shared by the services.
  #
  # @api private
  class Connection
    # A session token is valid for 24 hours, renew after 23 to be safe (same as the other SDKs)
    MAX_SESSION_AGE = 23 * 60 * 60

    NETWORK_ERRORS = [IOError, SocketError, SystemCallError, Timeout::Error, OpenSSL::SSL::SSLError].freeze

    attr_reader :base_url, :user_agent, :session_token

    def initialize(api_key:, base_url:, user_agent:, open_timeout:, read_timeout:)
      @api_key = api_key
      @base_url = base_url.chomp("/")
      @user_agent = user_agent
      @open_timeout = open_timeout
      @read_timeout = read_timeout
      @session_token = nil
      @authenticated_at = nil
    end

    def get(path, params: {}, headers: {})
      parse(request(Net::HTTP::Get, path, params: params, headers: headers))
    end

    def get_binary(path, accept:)
      request(Net::HTTP::Get, path, headers: { "Accept" => accept }).body
    end

    def post_form(path, params)
      parse(request(Net::HTTP::Post, path) { |req| req.set_form_data(params) })
    end

    def post_json(path, payload)
      response = request(Net::HTTP::Post, path, headers: { "Content-Type" => "application/json" }) do |req|
        req.body = JSON.generate(payload)
      end
      parse(response)
    end

    def authenticate
      return @session_token if session_valid?
      raise AuthError, "Couldn't log in: no api_key set" if @api_key.to_s.empty?

      uri = URI(@base_url)
      req = Net::HTTP::Post.new(uri)
      req["User-Agent"] = @user_agent
      req.set_form_data(apiToken: @api_key)
      response = perform(uri, req)

      token = response["Authorization"]
      unless response.is_a?(Net::HTTPSuccess) && token
        error = AuthError.from_response(response)
        raise AuthError.new("Couldn't log in: #{error.message}", code: error.code, status: error.status, body: error.body)
      end

      @authenticated_at = Time.now
      @session_token = token
    end

    private

    def request(verb, path, params: {}, headers: {})
      uri = URI("#{@base_url}/#{path.delete_prefix('/')}")
      uri.query = URI.encode_www_form(params) unless params.empty?

      req = verb.new(uri)
      req["Authorization"] = authenticate
      req["Accept"] = "application/json"
      req["User-Agent"] = @user_agent
      headers.each { |name, value| req[name] = value }
      yield req if block_given?

      response = perform(uri, req)
      return response if response.is_a?(Net::HTTPSuccess)

      error = Error.from_response(response)
      # The server no longer knows our token (expired or invalidated), so log in again on the next call
      @session_token = nil if error.code == "err_no_login"
      raise error
    end

    def perform(uri, req)
      Net::HTTP.start(uri.host, uri.port,
                      use_ssl: uri.scheme == "https",
                      open_timeout: @open_timeout,
                      read_timeout: @read_timeout) { |http| http.request(req) }
    rescue *NETWORK_ERRORS => e
      raise ConnectionError, "Couldn't reach #{uri.host}: #{e.message}"
    end

    def parse(response)
      return if response.body.to_s.empty?

      JSON.parse(response.body)
    rescue JSON::ParserError
      raise Error.new("Invalid JSON in response", status: response.code.to_i, body: response.body)
    end

    def session_valid?
      !@session_token.nil? && Time.now - @authenticated_at < MAX_SESSION_AGE
    end
  end
end
