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
manager.config.secret("typed", type: :key_value) do |fields|
  fields.integer(:port, default: 5432)
  fields.string(:host, required: true)
end
# @type var results: Array[AwsSecretsManager::ReadResult]
results = manager.fetch_many(["typed"])
results.each(&:success?)
manager.preload!(force: true)
manager.cache_info("typed")
manager.close

# @type var future: AwsSecretsManager::Future[AwsSecretsManager::value]
future = manager.fetch_async("db")
future.value(timeout: 0.5) if future.ready?
manager.fetch_all_async.value
manager.invalidate_many!(["db", "app"])
manager.invalidate_if_changed!("db", version_id: "checkpoint")
manager.reset_circuit! if manager.circuit_status == :open
