<p align="center">
  <img src="https://cdn.twikey.com/img/logo.png" height="64"/>
</p>
<h1 align="center">Twikey API client for Ruby</h1>

Want to allow your customers to pay in the most convenient way, then Twikey is right what you need.

Recurring or occasional payments via (Recurring) Credit Card, SEPA Direct Debit or any other payment method by bringing
your own payment service provider or by leveraging your bank contract.

Twikey offers a simple and safe multichannel solution to negotiate and collect recurring (or even occasional) payments.
Twikey has integrations with a lot of accounting and CRM packages. It is the first and only provider to operate on a
European level for Direct Debit and can work directly with all major Belgian and Dutch Banks. However you can use the
payment options of your favorite PSP to allow other customers to pay as well.

## Requirements ##

To use the Twikey API client, the following things are required:

+ Get yourself a [Twikey account](https://www.twikey.com).
+ Ruby >= 3.2
+ Up-to-date OpenSSL (or other SSL/TLS toolkit)

## Gem Installation ##

By far the easiest way to install the Twikey API client is to gem install it

    $ gem install twikey_sdk

## Usage ##

Parameters are passed as keyword arguments, named as in the [API documentation](https://api.twikey.com).
Responses are the parsed JSON, with string keys.

```ruby
require "twikey"

client = Twikey::Client.new(api_key: ENV.fetch("TWIKEY_API_KEY"))
# For the test environment add url: "https://api.beta.twikey.com/creditor"

invite = client.mandates.invite(ct: 123, email: "john@doe.com", firstname: "John", lastname: "Doe")
invite["url"]

client.paylinks.create(email: "john@doe.com", title: "Order 42", amount: "10.00")
client.invoices.create(number: "2024-001", title: "Invoice", amount: 10.0,
                       date: "2024-01-01", duedate: "2024-01-31",
                       customer: { customerNumber: "42", email: "john@doe.com" })
pdf = client.invoices.pdf(invoice_id)
```

### Feeds

Mandates, invoices, transactions and paylinks each have a `feed`, which reads the queue of updates until
it is empty.

```ruby
client.transactions.feed.each do |transaction|
  puts transaction["state"]
end
```

Items are handed out once. If you stop halfway (`break`, `first`, an exception), the rest of that batch is
skipped. Rewind with `feed(resume_after: event_id)` to receive them again.

### Errors

Everything raised is a `Twikey::Error`, with `code`, `status` and `body` when the API returned them.
`Twikey::AuthError` means logging in failed, `Twikey::ConnectionError` that the API could not be reached.

### Webhooks

```ruby
client.valid_webhook?(request.env["HTTP_X_SIGNATURE"], request.query_string) # => true or false
client.verify_webhook!(signature, payload)                                   # raises Twikey::Error
```

## Tests ##

    $ bundle exec rake test

The offline tests always run. The integration tests run when `TWIKEY_API_KEY` is set, and also use
`TWIKEY_API_URL` (default `https://api.beta.twikey.com`) and `CT` (default `1`).

## How to create anything ##

The api works the same way regardless if you want to create a mandate, a transaction, an invoice or even a paylink.
the following steps should be implemented:

1. Use the Twikey API client to create or import your item.

2. Once available, our platform will send an asynchronous request to the configured webhook
   to allow the details to be retrieved. As there may be multiple items ready for you a "feed" endpoint is provided
   which acts like a queue that can be read until empty till the next time.

3. The customer returns, and should be satisfied to see that the action he took is completed.

Find our full documentation online on [api.twikey.com](https://api.twikey.com).

## API documentation ##

If you wish to learn more about our API, please visit the [Twikey Api Page](https://api.twikey.com).
API Documentation is available in English.

## Want to help us make our API client even better? ##

Want to help us make our API client even better? We
take [pull requests](https://github.com/twikey/twikey-api-ruby/pulls).

## Support ##

Contact: [www.twikey.com](https://www.twikey.com)
