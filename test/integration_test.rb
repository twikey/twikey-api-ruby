require "test_helper"
require "faker"
require "date"

# Runs against a real environment, using the same variables as the Go SDK:
# TWIKEY_API_KEY, TWIKEY_API_URL (defaults to beta) and CT
class IntegrationTest < Minitest::Test
  # CI passes unset secrets as empty strings
  def self.env(name, default = nil)
    value = ENV[name].to_s
    value.empty? ? default : value
  end

  def setup
    api_key = self.class.env("TWIKEY_API_KEY")
    skip "No TWIKEY_API_KEY available" unless api_key

    WebMock.allow_net_connect!
    url = self.class.env("TWIKEY_API_URL", "https://api.beta.twikey.com")
    @client = Twikey::Client.new(api_key: api_key, url: "#{url.chomp('/')}/creditor")
    @ct = self.class.env("CT", "1")
  end

  def teardown
    WebMock.disable_net_connect!
  end

  def test_ping
    assert @client.ping
  end

  def test_mandate_invite
    invite = @client.mandates.invite(**customer)

    assert invite["mndtId"]
    assert invite["url"]
  end

  def test_mandate_sign
    # "paper" requires a template that allows paper signing, so import an
    # existing mandate like the other Twikey SDKs do
    mandate = @client.mandates.sign(**customer, method: "import", iban: "BE09363107700857")

    assert mandate["MndtId"]
  end

  def test_paylink_create
    paylink = @client.paylinks.create(**customer, title: "Ruby SDK test", amount: "10.00")

    assert paylink["url"]
  end

  def test_invoice_create
    number = "ruby-#{Time.now.strftime('%Y%m%d%H%M%S')}-#{rand(1000)}"
    invoice = @client.invoices.create(
      number: number, title: "Ruby SDK test", remittance: number, amount: 10.00,
      date: Date.today.iso8601, duedate: (Date.today + 30).iso8601,
      customer: { customerNumber: number, firstname: "John", lastname: "Doe", email: Faker::Internet.email,
                  address: "Abbey road", city: "Liverpool", zip: "1526", country: "BE", l: "en" }
    )

    assert invoice["id"]
  end

  def test_feeds
    [@client.mandates, @client.invoices, @client.transactions, @client.paylinks].each do |service|
      service.feed.each { |item| assert item }
    end
  end

  private

  def customer
    {
      ct: @ct,
      email: Faker::Internet.email,
      firstname: Faker::Name.first_name,
      lastname: Faker::Name.last_name,
      l: "en",
      address: "Abbey road",
      city: "Liverpool",
      zip: "1526",
      country: "BE"
    }
  end
end
