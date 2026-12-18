# frozen_string_literal: true

RSpec.describe(AwsSecretsManager::Manager, "warming") do
  it "refreshes early without ENV writes or a cache gap" do
    manager = described_class.new(region: "eu-west-1", client_options: { stub_responses: true },
      cache_ttl: 100, env_enabled: false, random: -> { 0.5 })
    manager.config.secret("warm")
    manager.client.stub_responses(:get_secret_value, { secret_string: "before" }, { secret_string: "after" })
    manager.preload!
    polls = Queue.new
    waiter = lambda do |condition, mutex, interval|
      polls << interval
      condition.wait(mutex, 20) if polls.size > 1
    end
    manager.start_refresh!(interval: 10, cache_only: true, waiter: waiter, on_error: ->(*) {})
    Timeout.timeout(2) { Thread.pass until polls.size >= 2 }
    expect(polls.pop).to(eq(10.5))
    expect(manager.fetch("warm")).to(eq("after"))
    expect(manager.last_refresh_at).to(be_a(Time))
    expect(ENV["WARM"]).to(be_nil)
  ensure
    manager.close
  end
end
