# frozen_string_literal: true

require "aws_secrets_manager"
require "securerandom"

endpoint = ENV.fetch("LOCALSTACK_ENDPOINT")
abort "Loopback only" unless endpoint.match?(%r{\Ahttp://127\.0\.0\.1:\d+\z})

manager = AwsSecretsManager::Manager.new(region: "us-east-1", batch: true, client_options: {
  endpoint: endpoint, credentials: Aws::Credentials.new("test", "test"),
})
client = manager.client
name = "asm-test-#{SecureRandom.hex(8)}"
created = []
begin
  first = client.create_secret(name: name, secret_string: '{"enabled":true}')
  created << first.arn
  second = client.create_secret(name: "#{name}-other", secret_string: "demo")
  created << second.arn
  raise "metadata" unless manager.exists?(first.arn)
  raise "version" unless manager.fetch_key(first.arn, "enabled", version_id: first.version_id)
  manager.config.secret(name, type: :key_value)
  manager.config.secret(second.name)
  raise "batch" unless manager.fetch_all.values == [{ "enabled" => true }, "demo"]

  client.put_secret_value(secret_id: second.arn, secret_string: "updated")
  raise "rotation" unless manager.fetch(second.arn) == "updated"
ensure
  created.each { |arn| client.delete_secret(secret_id: arn, force_delete_without_recovery: true) }
end
