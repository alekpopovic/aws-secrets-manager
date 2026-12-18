# frozen_string_literal: true

require "aws_secrets_manager"

AwsSecretsManager.configure do |settings|
  settings.region = "eu-west-1"
  settings.cache_ttl = 30
  settings.secret("prod/db", type: :key_value, only: ["host"])
end
AwsSecretsManager.validate!
manager = AwsSecretsManager::Manager.new(region: "eu-west-2")
# @type var keys: Array[String]
keys = manager.load!("prod/token", as: "APP_TOKEN")
keys.each { |key| ENV.fetch(key) }
# @type var running: bool
running = manager.refresh_running?
manager.stop_refresh! if running
