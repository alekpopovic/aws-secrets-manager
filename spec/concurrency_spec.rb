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
    expect {
      described_class.configure { |c|
               c.region = "changed"
               raise "stop" } }.to(raise_error("stop"))
    expect(described_class.config.region).to(be_nil)
  end
end

RSpec.describe(AwsSecretsManager::Manager, "concurrent misses") do
  it "shares a cold read across threads" do
    manager = described_class.new(region: "eu-west-1", client_options: { stub_responses: true }, cache_ttl: 30)
    manager.client.stub_responses(:get_secret_value, ->(_) {
                                                       sleep(0.03)
                                                       { secret_string: "shared" } })
    tasks = Array.new(12) { Thread.new { manager.fetch("same") } }
    expect(Timeout.timeout(3) { tasks.map(&:value).uniq }).to(eq(["shared"]))
    expect(manager.stats[:aws_requests]).to(eq(1))
  end
end

RSpec.describe(AwsSecretsManager::Manager, "parallel reads") do
  it "preserves ordering and reports errors" do
    manager = described_class.new(concurrency: 2, region: "eu-west-1", client_options: { stub_responses: true })
    manager.client.stub_responses(:get_secret_value, ->(ctx) { { secret_string: ctx.params[:secret_id] } })
    %w[first second third].each { |id| manager.config.secret(id) }
    expect(manager.fetch_all.values).to(eq(%w[first second third]))
    manager.client.stub_responses(:get_secret_value, "AccessDeniedException")
    expect { manager.load! }.to(raise_error(AwsSecretsManager::AccessDeniedError))
  end
end

RSpec.describe(AwsSecretsManager, "overlapping loads") do
  include_context "stubbed AWS"

  ["alpha", "beta"].each do |second|
    it "handles a concurrent write for #{second}" do
      started = Queue.new
      release = Queue.new
      client.stub_responses(:get_secret_value, lambda do |_|
        started << true
        release.pop
        { secret_string: "first" }
      end, { secret_string: "second" })
      task = Thread.new do
        described_class.load!("alpha")
      rescue AwsSecretsManager::StaleLoadError
        :stale
      end
      Timeout.timeout(3) { started.pop }
      described_class.load!(second)
      release << true
      expect(task.value).to(eq(second == "alpha" ? :stale : ["ALPHA"]))
      expect(ENV[second.upcase]).to(eq("second"))
    ensure
      release << true
      task&.join
    end
  end
end

RSpec.describe(AwsSecretsManager::Manager, "lock isolation") do
  it "lets a second manager work during configuration" do
    first = described_class.new
    second = described_class.new
    first.configure do
      Timeout.timeout(2) { Thread.new { second.configure { |cfg| cfg.region = "eu-west-1" } }.join }
    end
    expect(second.config.region).to(eq("eu-west-1"))
  end
end
