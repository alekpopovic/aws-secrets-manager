# frozen_string_literal: true

# Place in config/providers/secrets.rb of a Hanami application.
require "aws_secrets_manager"

Hanami.app.register_provider(:secrets) do
  start do
    manager = AwsSecretsManager::Manager.new(region: ENV.fetch("AWS_REGION"), cache_ttl: 60, env_enabled: false)
    register("secrets", manager)
  end

  stop do
    target["secrets"].close
  end
end
