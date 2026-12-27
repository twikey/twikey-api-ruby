# frozen_string_literal: true

require "openssl"

module Twikey
  class Client
    DEFAULT_URL = "https://api.twikey.com/creditor"

    def initialize(api_key:, url: DEFAULT_URL, user_agent: "twikey-ruby/v#{VERSION}",
                   open_timeout: 10, read_timeout: 30)
      @api_key = api_key
      @connection = Connection.new(api_key: api_key, base_url: url, user_agent: user_agent,
                                   open_timeout: open_timeout, read_timeout: read_timeout)
    end

    def base_url = @connection.base_url

    def user_agent = @connection.user_agent

    def session_token = @connection.session_token

    # Logs in if needed, raises AuthError or ConnectionError when that fails
    def ping
      @connection.authenticate
      true
    end

    def mandates
      @mandates ||= MandateService.new(@connection)
    end

    def invoices
      @invoices ||= InvoiceService.new(@connection)
    end

    def transactions
      @transactions ||= TransactionService.new(@connection)
    end

    def paylinks
      @paylinks ||= PaylinkService.new(@connection)
    end

    # Whether the signature header of a webhook matches its payload
    def valid_webhook?(signature, payload)
      expected = OpenSSL::HMAC.hexdigest("SHA256", @api_key, payload).upcase
      OpenSSL.secure_compare(expected, signature.to_s)
    end

    def verify_webhook!(signature, payload)
      return true if valid_webhook?(signature, payload)

      raise Error, "Invalid webhook signature"
    end

    # Keep the api key out of logs and consoles
    def inspect = "#<#{self.class.name} base_url=#{base_url.inspect}>"
  end
end
