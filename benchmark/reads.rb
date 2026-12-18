# frozen_string_literal: true

require "benchmark/ips"
require "aws_secrets_manager"

cached, direct = [60, 0].map do |ttl|
  manager = AwsSecretsManager::Manager.new(region: "eu-west-1", cache_ttl: ttl, client_options: { stub_responses: true })
  manager.client.stub_responses(:get_secret_value, secret_string: '{"port":5432}')
  manager
end

Benchmark.ips do |x|
  x.config(time: 2, warmup: 1)
  x.report("cached") { cached.fetch_key("db", "port") }
  x.report("stubbed SDK") { direct.fetch_key("db", "port") }
  x.compare!
end
