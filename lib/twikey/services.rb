# frozen_string_literal: true

require "uri"

module Twikey
  # Parameters are passed as keyword arguments, named as in the API documentation
  # (https://api.twikey.com). Responses are the parsed JSON, with string keys.
  class Service
    def initialize(connection)
      @connection = connection
    end

    private

    def build_feed(path, key, params, resume_after)
      Feed.new(@connection, path, key, params: params, resume_after: resume_after)
    end
  end

  class MandateService < Service
    def invite(**params)
      @connection.post_form("invite", params)
    end

    def sign(**params)
      @connection.post_form("sign", params)
    end

    def feed(resume_after: nil, **params)
      build_feed("mandate", "Messages", params, resume_after)
    end
  end

  class InvoiceService < Service
    def create(**attributes)
      @connection.post_json("invoice", attributes)
    end

    # The PDF of an invoice as a binary String
    def pdf(invoice_id)
      @connection.get_binary("invoice/#{URI.encode_uri_component(invoice_id)}/pdf", accept: "application/pdf")
    end

    def feed(resume_after: nil, **params)
      build_feed("invoice", "Invoices", params, resume_after)
    end
  end

  class TransactionService < Service
    def feed(resume_after: nil, **params)
      build_feed("transaction", "Entries", params, resume_after)
    end
  end

  class PaylinkService < Service
    def create(**params)
      @connection.post_form("payment/link", params)
    end

    def feed(resume_after: nil, **params)
      build_feed("payment/link/feed", "Links", params, resume_after)
    end
  end
end
