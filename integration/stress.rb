# frozen_string_literal: true

require "aws_secrets_manager"
require "timeout"
require "weakref"

manager = AwsSecretsManager::Manager.new(region: "eu-west-1", cache_ttl: 60,
  cache_size: 8, client_options: { stub_responses: true })
manager.client.stub_responses(:get_secret_value, ->(ctx) { { secret_string: ctx.params[:secret_id] } })
Timeout.timeout(60) do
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
    sleep(Float(ENV.fetch("ASM_SOAK_SECONDS", "1")))
    raise "Refresh failed" unless failures.empty? && manager.last_refresh_at && manager.refresh_running?
  ensure
    manager.stop_refresh!
  end
end
