# frozen_string_literal: true

require "json"

module Twikey
  # Base class of everything this library raises.
  class Error < StandardError
    # Twikey error code (eg. "err_no_login"), HTTP status and raw response body.
    # All nil when the error did not come from an API response.
    attr_reader :code, :status, :body

    def initialize(message = nil, code: nil, status: nil, body: nil)
      super(message)
      @code = code
      @status = status
      @body = body
    end

    def self.from_response(response)
      details = begin
        JSON.parse(response.body.to_s)
      rescue JSON::ParserError
        nil
      end
      details = {} unless details.is_a?(Hash)

      code = response["ApiError"] || details["code"]
      message = details["message"] || code || response.message

      new("HTTP #{response.code}: #{message}", code: code, status: response.code.to_i, body: response.body)
    end
  end

  # Logging in failed.
  class AuthError < Error; end

  # The API could not be reached.
  class ConnectionError < Error; end
end
