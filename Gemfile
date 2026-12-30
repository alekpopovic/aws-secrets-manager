# frozen_string_literal: true

source "https://rubygems.org"

gemspec
gem "aws-sdk-secretsmanager", ENV["SECRETS_SDK"] if ENV["SECRETS_SDK"]
gem "json", ENV["JSON_VERSION"] if ENV["JSON_VERSION"]

gem "rake"
gem "redis", "~> 5.0", require: false
gem "rspec"
gem "rubocop-shopify"
gem "rubocop", "~> 1.90.0", require: false
gem "dotenv"
gem "rails", ENV.fetch("RAILS_VERSION", "~> 8.1.0")
gem "simplecov", "~> 1.3", require: false
gem "benchmark-ips", require: false

if ENV["QUALITY_TOOLS"] == "1"
  gem "rbs", "~> 4.3", require: false
  gem "steep", "~> 2.2", require: false
  gem "yard", "~> 0.9.47", require: false
  gem "reek", "~> 6.5", require: false
  gem "mutant-rspec", "~> 0.17.1", require: false
end
