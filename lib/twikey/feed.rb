# frozen_string_literal: true

module Twikey
  # A feed is a queue on the server: every request returns the next batch of
  # updates, until an empty batch is returned. Items are not handed out twice,
  # so when you stop halfway through, the rest of that batch is skipped unless
  # you rewind with +resume_after+.
  class Feed
    include Enumerable

    def initialize(connection, path, key, params: {}, resume_after: nil)
      @connection = connection
      @path = path
      @key = key
      @params = params
      @resume_after = resume_after
    end

    def each
      return enum_for(:each) unless block_given?

      headers = @resume_after ? { "X-RESUME-AFTER" => @resume_after.to_s } : {}
      loop do
        page = @connection.get(@path, params: @params, headers: headers)
        items = page&.fetch(@key, nil)
        break if items.nil? || items.empty?

        items.each { |item| yield item }
        headers = {} # only rewind once
      end
      self
    end
  end
end
