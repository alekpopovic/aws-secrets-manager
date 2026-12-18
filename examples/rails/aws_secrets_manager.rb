# frozen_string_literal: true

# Place in config/initializers after reviewing the allowlist.
require "aws_secrets_manager"

if ENV["AWS_SECRETS_ENABLED"] == "true"
  AwsSecretsManager.configure do |config|
    config.region = ENV.fetch("AWS_REGION")
    config.strict = true
    config.prefix = "APP_"
    config.secret(ENV.fetch("AWS_SECRET_NAME"), type: :key_value, only: %w[apiToken])
  end
  AwsSecretsManager.load!
end
