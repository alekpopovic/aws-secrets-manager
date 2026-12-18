# frozen_string_literal: true

require "timeout"

RSpec.describe(AwsSecretsManager, "concurrent calls") do
  include_context "stubbed AWS"

  it "discards an older response after reset and another load" do
    started = Queue.new
    release = Queue.new
    client.stub_responses(:get_secret_value, lambda do |_|
      started << true
      release.pop
      { secret_string: "old" }
    end, { secret_string: "new" })
    task = Thread.new do
      described_class.load!("race")
    rescue AwsSecretsManager::StaleLoadError
      :stale
    end
    Timeout.timeout(3) { started.pop }
    described_class.reset!
    described_class.load!("race")
    release << true
    expect(task.value).to(eq(:stale))
    expect(ENV["RACE"]).to(eq("new"))
  ensure
    release << true
    task&.join
  end
end

RSpec.describe(AwsSecretsManager, "configuration snapshots") do
  it "copies nested definitions and rolls back failed configuration" do
    names = ["host"]
    described_class.config.secret("demo", type: :key_value, only: names)
    names.clear
    expect(described_class.config.secrets.first[:only]).to(eq(["host"]))
    expect { described_class.configure { |c| c.region = "changed"; raise "stop" } }.to(raise_error("stop"))
    expect(described_class.config.region).to(be_nil)
  end
end

RSpec.describe(AwsSecretsManager::Manager, "concurrent misses") do
  it "shares a cold read across threads" do
    manager = described_class.new(region: "eu-west-1", client_options: { stub_responses: true }, cache_ttl: 30)
    manager.client.stub_responses(:get_secret_value, ->(_) { sleep(0.03); { secret_string: "shared" } })
    tasks = Array.new(12) { Thread.new { manager.fetch("same") } }
    expect(Timeout.timeout(3) { tasks.map(&:value).uniq }).to(eq(["shared"]))
    expect(manager.stats[:aws_requests]).to(eq(1))
  end
end
