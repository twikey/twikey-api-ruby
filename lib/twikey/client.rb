require 'net/http'
require 'json'
require 'uri'

module Twikey
  class Error < StandardError; end
  class AuthError < StandardError; end

  VERSION = '0.1.0'

  class Client
    # A session token is valid for 24 hours, renew after 23 to be safe (same as the other SDKs)
    MAX_SESSION_AGE = 23 * 60 * 60

    attr_reader :base_url, :session_token, :user_agent

    def initialize(api_key:, url: 'https://api.twikey.com/creditor', user_agent: "twikey-ruby/v#{VERSION}")
      @api_key = api_key
      @user_agent = user_agent
      unless url.end_with?('/')
        url = url+ '/'
      end

      @base_url = url
      @session_token = nil
      @auth_time = Time.at(0)
    end

    def ping
      self::authenticate
    end

    def mandates
      @mandates ||= MandateService.new(self)
    end

    def invoices
      @invoices ||= InvoiceService.new(self)
    end

    def transactions
      @transactions ||= TransactionService.new(self)
    end

    def paylinks
      @paylinks ||= PaylinkService.new(self)
    end

    def verify_webhook(signature_header, payload)
      digest = OpenSSL::Digest.new('sha256')
      computed = OpenSSL::HMAC.hexdigest(digest, @api_key, payload).upcase

      if signature_header == computed
        true
      else
        raise Twikey::Error.new("Invalid webhook signature")
      end
    rescue => e
      raise Twikey::Error.new("Failed to verify webhook: #{e.message}")
    end


    def get(path, params = {})
      uri = URI.parse(join_url(@base_url, path))
      uri.query = URI.encode_www_form(params) unless params.empty?
      request = Net::HTTP::Get.new(uri)
      request['Authorization'] = authenticate
      request['Accept'] = 'application/json'
      request['User-Agent'] = @user_agent
      perform_request(uri, request)
    end

    def get_binary(path, params = {})
      uri = URI.parse(join_url(@base_url, path))
      uri.query = URI.encode_www_form(params) unless params.empty?
      request = Net::HTTP::Get.new(uri)
      request['Authorization'] = authenticate
      request['Accept'] = 'application/pdf'
      request['User-Agent'] = @user_agent
      perform_binary_request(uri, request)
    end

    def post(path, body = {}, form: false)
      uri = join_url(@base_url, path)
      request = Net::HTTP::Post.new(uri)
      request['Authorization'] = authenticate
      request['Accept'] = 'application/json'
      request['User-Agent'] = @user_agent
      if form
        request.set_form_data(body)
      else
        request['Content-Type'] = 'application/json'
        request.body = JSON.dump(body)
      end
      perform_request(uri, request)
    end

    private

    def authenticate()
      if @api_key
        if @session_token && (Time.now - @auth_time) < MAX_SESSION_AGE
          return @session_token
        end

        uri = URI.parse(@base_url)
        request = Net::HTTP::Post.new(uri)
        request['User-Agent'] = @user_agent
        request.set_form_data({ apiToken: @api_key })

        http = Net::HTTP.new(uri.host, uri.port)
        http.use_ssl = (uri.scheme == 'https')

        response = http.request(request)
        @session_token = response['Authorization']
        if @session_token != nil
          @auth_time = Time.now
          return @session_token
        end
        raise AuthError, "Couldn't log in: #{response.body}"
      end
      raise AuthError, "Couldn't log in: no api_key set"
    end

    # The server no longer knows our token (expired or invalidated), so log in again on the next call
    def reset_session
      @session_token = nil
      @auth_time = Time.at(0)
    end

    def join_url(*parts)
      parts.map.with_index do |part, index|
        index.zero? ? part.to_s.chomp('/') : part.to_s.gsub(%r{(^/|/$)}, '')
      end.join('/')
    end


    def perform_request(uristr, request)
      uri = URI(uristr)
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = uri.scheme == 'https'
      response = http.request(request)

      case response
      when Net::HTTPSuccess
        JSON.parse(response.body)
      else
        reset_session if response['ApiError'] == 'err_no_login'
        raise Error, "HTTP #{response.code}: #{response.message}\n#{response.body}"
      end
    end

    def perform_binary_request(uristr, request)
      uri = URI(uristr)
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = uri.scheme == 'https'
      response = http.request(request)

      case response
      when Net::HTTPSuccess
        response.body
      else
        reset_session if response['ApiError'] == 'err_no_login'
        raise Error, "HTTP #{response.code}: #{response.message}\n#{response.body}"
      end
    end
  end


  class Twikey::Feed
    include Enumerable

    def initialize(&fetch_block)
      @fetch_block = fetch_block
      @position = nil
    end

    def each
      loop do
        options = {}
        options[:position] = @position if @position

        page = @fetch_block.call(options)
        break if page.empty?

        page.each do |item|
          yield item
        end

        # Update the position if you track it
        @position = page.last[:position] if page.last && page.last[:position]
      end
    end
  end

  class MandateService
    def initialize(client)
      @client = client
    end

    def feed(params = {})
      Twikey::Feed.new do |options|
        @client.get('/mandate', params)["Messages"]
      end
    end

    def invite(params)
      @client.post('invite', params, form: true)
    end

    def sign(params)
      @client.post('sign', params, form: true)
    end
  end

  class InvoiceService
    def initialize(client)
      @client = client
    end

    def feed(params = {})
      Twikey::Feed.new do |options|
        @client.get('/invoice', params)["Invoices"]
      end
    end

    def create_invoice(params)
      @client.post('/invoice', params)
    end

    def pdf(invoice_id)
      @client.get_binary("/invoice/#{invoice_id}/pdf")
    end
  end

  class TransactionService
    def initialize(client)
      @client = client
    end

    def get(params = {})
      @client.get('/transaction', params)
    end

    def feed(params = {})
      Twikey::Feed.new do |options|
        @client.get('/transaction', params)["Entries"]
      end
    end
  end

  class PaylinkService
    def initialize(client)
      @client = client
    end

    def new(params = {})
      @client.post('/payment/link', params, form: true)
    end

    def feed(params = {})
      Twikey::Feed.new do |options|
        @client.get('/payment/link/feed', params)["Links"]
      end
    end
  end
end
