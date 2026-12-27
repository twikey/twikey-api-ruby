# frozen_string_literal: true

require_relative "lib/twikey/version"

Gem::Specification.new do |spec|
  spec.name          = "twikey_sdk"
  spec.version       = Twikey::VERSION
  spec.authors       = ["Koen Serry"]
  spec.summary       = "Ruby SDK for Twikey API"
  spec.homepage      = "https://github.com/twikey/twikey-api-ruby"
  spec.license       = "MIT"
  spec.files         = Dir["lib/**/*.rb", "README.md", "LICENSE"]
  spec.require_paths = ["lib"]

  spec.required_ruby_version = ">= 3.2"
  spec.add_dependency "json", "~> 2.0"
end
