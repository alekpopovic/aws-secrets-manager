# frozen_string_literal: true

require "aws_secrets_manager"
def elapsed
  started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  yield
  Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
end

manager = AwsSecretsManager::Manager.new(region: "eu-west-1", cache_ttl: 120, client_options: { stub_responses: true })
manager.client.stub_responses(:get_secret_value, secret_string: "value")
manager.fetch("warm")
cached = elapsed { 1_000.times { manager.fetch("warm") } } / 1_000
direct = elapsed { 100.times { manager.fetch("direct", cache_ttl: 0) } } / 100
puts "Cached #{cached.round(6)} s, stub SDK #{direct.round(6)} s"
abort "Cache regression" unless cached < direct && manager.stats[:aws_requests] == 101
