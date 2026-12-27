require "test_helper"

# Offline tests, all HTTP traffic is stubbed
class ClientTest < Minitest::Test
  BASE = "https://api.example.test/creditor"

  def setup
    @client = Twikey::Client.new(api_key: "1234", url: BASE)
    @login = stub_request(:post, BASE)
             .with(body: { "apiToken" => "1234" })
             .to_return(headers: { "Authorization" => "session" })
  end

  def test_session_is_reused
    assert @client.ping
    assert @client.ping
    assert_requested @login, times: 1
  end

  def test_session_is_renewed_after_23_hours
    @client.ping
    later = Time.now + Twikey::Connection::MAX_SESSION_AGE + 1
    Time.stub(:now, later) { @client.ping }

    assert_requested @login, times: 2
  end

  def test_failed_login
    stub_request(:post, BASE).to_return(status: 401, headers: { "ApiError" => "err_invalid_apitoken" })

    error = assert_raises(Twikey::AuthError) { @client.ping }
    assert_equal "err_invalid_apitoken", error.code
    assert_equal 401, error.status
    assert_kind_of Twikey::Error, error
  end

  def test_network_failure_is_wrapped
    stub_request(:post, BASE).to_timeout

    assert_raises(Twikey::ConnectionError) { @client.ping }
  end

  def test_api_error_and_relogin
    stub_request(:get, "#{BASE}/mandate")
      .to_return(status: 400, headers: { "ApiError" => "err_no_login" },
                 body: '{"code":"err_no_login","message":"Please log in"}')

    error = assert_raises(Twikey::Error) { @client.mandates.feed.to_a }
    assert_equal "err_no_login", error.code
    assert_equal "HTTP 400: Please log in", error.message

    @client.ping
    assert_requested @login, times: 2
  end

  def test_invalid_json
    stub_request(:post, "#{BASE}/invite").to_return(body: "<html>")

    assert_raises(Twikey::Error) { @client.mandates.invite(ct: 1) }
  end

  def test_invite_and_sign_are_form_encoded
    %w[invite sign].each do |action|
      stub = stub_request(:post, "#{BASE}/#{action}")
             .with(body: { "ct" => "1", "email" => "john@doe.com" },
                   headers: { "Authorization" => "session", "User-Agent" => "twikey-ruby/v#{Twikey::VERSION}" })
             .to_return(body: '{"mndtId":"A"}')

      assert_equal "A", @client.mandates.public_send(action, ct: 1, email: "john@doe.com")["mndtId"]
      assert_requested stub
    end
  end

  def test_feed_reads_until_empty_and_rewinds_once
    url = "#{BASE}/mandate?include=id&include=seq"
    stub_request(:get, url).to_return({ body: '{"Messages":[{"EvtId":1}]}' },
                                      { body: '{"Messages":[{"EvtId":2}]}' },
                                      { body: '{"Messages":[]}' })

    items = @client.mandates.feed(include: %w[id seq], resume_after: 42).map { |m| m["EvtId"] }

    assert_equal [1, 2], items
    assert_requested :get, url, times: 3
    assert_requested :get, url, headers: { "X-Resume-After" => "42" }, times: 1
  end

  def test_other_feeds
    { invoices: ["invoice", "Invoices"],
      transactions: ["transaction", "Entries"],
      paylinks: ["payment/link/feed", "Links"] }.each do |service, (path, key)|
      stub_request(:get, "#{BASE}/#{path}")
        .to_return({ body: %({"#{key}":[{"id":1}]}) }, { body: %({"#{key}":[]}) })

      assert_equal [{ "id" => 1 }], @client.public_send(service).feed.to_a
    end
  end

  def test_create_invoice
    stub = stub_request(:post, "#{BASE}/invoice")
           .with(body: '{"number":"1","customer":{"email":"john@doe.com"}}',
                 headers: { "Content-Type" => "application/json" })
           .to_return(body: '{"id":"abc"}')

    assert_equal "abc", @client.invoices.create(number: "1", customer: { email: "john@doe.com" })["id"]
    assert_requested stub
  end

  def test_invoice_pdf
    stub_request(:get, "#{BASE}/invoice/a%20b/pdf")
      .with(headers: { "Accept" => "application/pdf" })
      .to_return(body: "%PDF-1.4")

    assert_equal "%PDF-1.4", @client.invoices.pdf("a b")
  end

  def test_create_paylink
    stub = stub_request(:post, "#{BASE}/payment/link")
           .with(body: { "title" => "Test", "amount" => "10.0" })
           .to_return(body: '{"id":1,"url":"https://pay"}')

    assert_equal 1, @client.paylinks.create(title: "Test", amount: 10.0)["id"]
    assert_requested stub
  end

  def test_webhook
    signature = "55261CBC12BF62000DE1371412EF78C874DBC46F513B078FB9FF8643B2FD4FC2"

    assert @client.valid_webhook?(signature, "abc=123&name=abc")
    assert @client.verify_webhook!(signature, "abc=123&name=abc")
    refute @client.valid_webhook?("nope", "abc=123&name=abc")
    refute @client.valid_webhook?(nil, "abc=123&name=abc")
    assert_raises(Twikey::Error) { @client.verify_webhook!("nope", "abc=123&name=abc") }
  end

  def test_inspect_hides_the_api_key
    refute_includes @client.inspect, "1234"
  end
end
