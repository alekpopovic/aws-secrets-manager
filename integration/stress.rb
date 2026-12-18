# frozen_string_literal: true

require "aws_secrets_manager"
require "timeout"
require "weakref"

manager = AwsSecretsManager::Manager.new(region: "eu-west-1", cache_ttl: 60,
  cache_size: 8, client_options: { stub_responses: true })
manager.client.stub_responses(:get_secret_value, ->(ctx) { { secret_string: ctx.params[:secret_id] } })
soak_seconds = Float(ENV.fetch("ASM_SOAK_SECONDS", "1"))
Timeout.timeout(60 + soak_seconds) do
  Array.new(32) do
    Thread.new do
      100.times { raise "Cache mismatch" unless manager.fetch("shared") == "shared" }
    end
  end.each(&:value)
  raise "Cold miss was duplicated" unless manager.stats[:aws_requests] == 1

  200.times { |index| manager.fetch("key-#{index}") }
  raise "Cache exceeded capacity" unless manager.stats[:cache_entries] == 8

  manager.config.secret("asm_poll")
  failures = Queue.new
  manager.start_refresh!(interval: 0.005, on_error: ->(error) { failures << error })
  begin
    sleep(soak_seconds)
    raise "Refresh failed" unless failures.empty? && manager.last_refresh_at && manager.refresh_running?
  ensure
    manager.stop_refresh!
  end
end

def discarded_cache
  settings = AwsSecretsManager::Config::Configuration.new
  settings.cache_ttl = 30
  settings.cache_size = 1
  cache = AwsSecretsManager::Cache.new
  value = String.new("sample")
  cache.lookup([{ name: "one" }], settings) { [value] }
  cache.lookup([{ name: "two" }], settings) { ["next"] }
  [cache, WeakRef.new(value)]
end

samples = Array.new(100) { discarded_cache }
GC.start(full_mark: true, immediate_sweep: true)
abort "Evicted payloads retained" if samples.count { |_, reference| reference.weakref_alive? } > 2
