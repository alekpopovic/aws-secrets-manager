# frozen_string_literal: true

require "active_support"
require "active_support/cache"
require "active_support/core_ext/time"
require "active_support/message_encryptor"
require "redis"
require "aws_secrets_manager"

port = Integer(ENV.fetch("ASM_REDIS_PORT"))
client = Redis.new(host: "127.0.0.1", port: port)
key = SecureRandom.random_bytes(32)
namespace = SecureRandom.uuid

[:redis, :rails].each do |backend|
  store = backend == :redis ? client : ActiveSupport::Cache::RedisCacheStore.new(redis: client)
  readers = Array.new(2) do
    encryptor = ActiveSupport::MessageEncryptor.new(key, cipher: "aes-256-gcm", serializer: :json)
    shared = AwsSecretsManager::SharedCache.public_send(backend, store, namespace: "#{namespace}-#{backend}", encryptor: encryptor)
    AwsSecretsManager::Manager.new(region: "eu-west-1", client_options: { stub_responses: true }, cache_ttl: 60, shared_cache: shared)
  end
  writer, reader = readers
  writer.client.stub_responses(:get_secret_value, secret_string: "original")
  reader.client.stub_responses(:get_secret_value, secret_string: "rotated")
  writer.fetch("demo")
  abort "Shared read missed" unless reader.fetch("demo") == "original" && reader.client.api_requests.empty?

  reader.invalidate!("demo")
  abort "Shared refresh missed" unless reader.fetch("demo") == "rotated" && writer.fetch("demo") == "rotated"

  writer.fetch("expiring", cache_ttl: 0.1)
  sleep(0.2)
  abort "Shared entry did not expire" unless reader.fetch("expiring", cache_ttl: 0.1) == "rotated"

  readers.each(&:close)
  puts "#{backend} cache integration passed"
end
client.close
