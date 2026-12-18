# frozen_string_literal: true

RSpec.describe(AwsSecretsManager, "cache") do
  include_context "stubbed AWS"

  it "isolates cache entries from callers and reports only metadata" do
    events = []
    described_class.configure do |config|
      config.cache_ttl = 30
      config.instrumenter = ->(event, **data) { events << [event, data] }
    end
    client.stub_responses(:get_secret_value, secret_string: '{"nested":["secret"]}')
    described_class.fetch("db", type: :key_value)["nested"].first.clear
    expect(described_class.fetch("db", type: :key_value)["nested"]).to(eq(["secret"]))
    expect(client.api_requests.size).to(eq(1))
    expect(events.map(&:first)).to(eq([:cache_miss, :fetch, :cache_hit]))
    expect(events.select { |event, _| event == :fetch }).to(match([[:fetch, { count: 1, duration: kind_of(Float), success: true }]]))
  end

  it "expires entries and bypasses cache on reload" do
    described_class.config.cache_ttl = 60
    described_class.config.secret("example")
    allow(Process).to(receive(:clock_gettime).and_call_original)
    now = 0
    allow(Process).to(receive(:clock_gettime).with(Process::CLOCK_MONOTONIC) { now })
    client.stub_responses(:get_secret_value, { secret_string: "a" }, { secret_string: "b" }, { secret_string: "c" })
    described_class.load!
    now = 61
    described_class.load!
    expect(ENV["EXAMPLE"]).to(eq("b"))
    described_class.reload!
    expect(ENV["EXAMPLE"]).to(eq("c"))
  end
end

RSpec.describe(AwsSecretsManager, "client isolation") do
  it "does not serve cached data from a previous client" do
    described_class.config.cache_ttl = 60
    %w[first second].each do |value|
      client = Aws::SecretsManager::Client.new(region: "eu-west-1", stub_responses: true)
      client.stub_responses(:get_secret_value, secret_string: value)
      described_class.config.client = client
      expect(described_class.fetch("db")).to(eq(value))
    end
  end
end

RSpec.describe(AwsSecretsManager, "telemetry") do
  include_context "stubbed AWS"

  it "preserves results and errors when both hooks fail" do
    described_class.config.instrumenter = ->(*) { raise "offline" }
    described_class.config.instrumentation_error = ->(*) { raise "offline" }
    client.stub_responses(:get_secret_value, { secret_string: "ok" }, "AccessDeniedException")
    expect(described_class.fetch("db")).to(eq("ok"))
    expect { described_class.fetch("db") }.to(raise_error(AwsSecretsManager::AccessDeniedError))
  end
end

RSpec.describe(AwsSecretsManager, "cache controls") do
  include_context "stubbed AWS"

  it "reuses individual results, evicts and invalidates" do
    described_class.config.cache_ttl = 60
    described_class.config.cache_size = 2
    client.stub_responses(:get_secret_value, secret_string: "ok")
    described_class.fetch_all(%w[a b].map { |name| { name: name, type: :plaintext } })
    described_class.fetch("a")
    described_class.fetch("c")
    described_class.fetch("a")
    expect(described_class.stats[:cache_evictions]).to(eq(1))
    expect(described_class.stats).to(include(cache_entries: 2, cache_hits: 2, aws_requests: 3))
    described_class.invalidate!("c")
    expect(described_class.stats[:cache_entries]).to(eq(1))
    described_class.clear_cache!
    expect(described_class.stats[:cache_entries]).to(eq(0))
  end
end

RSpec.describe(AwsSecretsManager, "per-secret TTL") do
  include_context "stubbed AWS"

  it "caches only selected definitions and discards old revisions" do
    client.stub_responses(:get_secret_value, secret_string: "ok")
    described_class.config.secret("one", cache_ttl: 20)
    described_class.config.secret("two")
    2.times { described_class.fetch_all }
    expect(client.api_requests.size).to(eq(3))
    described_class.config.region = "us-east-1"
    expect(described_class.stats[:cache_entries]).to(eq(0))
    expect { described_class.fetch("db", cache_ttl: -1) }.to(raise_error(AwsSecretsManager::ValidationError))
  end
end

RSpec.describe(AwsSecretsManager::Cache, "wait deadlines") do
  it "bounds waiting without cancelling the original request" do
    settings = AwsSecretsManager::Config::Configuration.new
    settings.cache_ttl = 30
    settings.cache_wait_timeout = 0.01
    key = [{ name: "demo" }]
    subject.lookup(key, settings) do
      waiter = Thread.new do
        expect { subject.lookup(key, settings) }.to(raise_error(AwsSecretsManager::FetchError))
      end
      waiter.value
      ["fresh"]
    end
    expect(subject.lookup(key, settings)).to(eq(["fresh"]))
  end
end

RSpec.describe(AwsSecretsManager::Cache, "transient failures") do
  it "serves stale data only within the grace window for transient failures" do
    settings = AwsSecretsManager::Config::Configuration.new
    settings.cache_ttl = 10
    settings.stale_if_error = 5
    key = [{ name: "demo" }]
    clock = 0
    allow(subject).to(receive(:now) { clock })
    subject.lookup(key, settings) { ["old"] }
    clock = 11
    expect(subject.lookup(key, settings) { raise AwsSecretsManager::TransientError }).to(eq(["old"]))
    expect { subject.lookup(key, settings) { raise AwsSecretsManager::AccessDeniedError } }.to(raise_error(AwsSecretsManager::AccessDeniedError))
    expect(subject.stats[:cache_entries]).to(eq(0))
    clock = 16
    expect { subject.lookup(key, settings) { raise AwsSecretsManager::TransientError } }.to(raise_error(AwsSecretsManager::TransientError))
  end
end

RSpec.describe(AwsSecretsManager::Cache, "retained strings") do
  it "counts string bytes in nested values without exposing contents" do
    settings = AwsSecretsManager::Config::Configuration.new
    settings.cache_ttl = 10
    subject.lookup([{ name: "id" }], settings) { [["name", { "key" => ["é", 42] }]] }
    expect(subject.stats[:cached_string_bytes]).to(eq(9))
  end
end
