# frozen_string_literal: true

require "tempfile"

RSpec.describe(AwsSecretsManager, "validation boundaries") do
  include_context "stubbed AWS"

  [{ as: "a" }, { only: [nil] }, { mapping: { a: 1 } }, { prefix: false }, { optional: 1 },
    { region: "" }, { unknown: true }, { type: :plaintext, flatten: true }].each do |options|
    it "rejects invalid #{options.keys.join(", ")} options" do
      expect { described_class.fetch("x", **{ type: :key_value }.merge(options)) }.to(raise_error(AwsSecretsManager::ValidationError))
      expect(client.api_requests).to(be_empty)
    end
  end

  { concurrency: 0, cache_size: -1, cache_ttl: -1, on_missing: :unknown, protected_keys: [nil] }.each do |key, value|
    it "rejects invalid #{key}" do
      expect { AwsSecretsManager::Manager.new(**{ key => value }) }.to(raise_error(AwsSecretsManager::ConfigurationError))
    end
  end

  it "accepts a manager block and rejects unknown options" do
    manager = AwsSecretsManager::Manager.new { |settings| settings.region = "eu-west-1" }
    expect(manager.config.region).to(eq("eu-west-1"))
    expect { AwsSecretsManager::Manager.new(unknown: true) }.to(raise_error(AwsSecretsManager::ConfigurationError))
  end

  it "rejects invalid loader arguments and duplicate result keys" do
    expect { described_class.get_secret_value(nil) }.to(raise_error(AwsSecretsManager::ValidationError))
    item = { name: "db", type: :plaintext }
    expect { described_class.fetch_all([item, item]) }.to(raise_error(AwsSecretsManager::ValidationError))
  end

  it "rejects invalid YAML keys and regions" do
    ["unknown: false", "region: []\nsecrets: [{name: demo, type: plaintext}]"].each do |yaml|
      Tempfile.create do |file|
        file.write(yaml)
        file.flush
        expect { described_class.config.load_yaml(file.path) }.to(raise_error(AwsSecretsManager::ConfigurationError))
      end
    end
  end

  it "rejects ambiguous nested and invalid targets" do
    writer = AwsSecretsManager::EnvWriter.new
    expect { writer.add("0", "v") }.to(raise_error(AwsSecretsManager::InvalidSecretFormatError))
    expect do
      writer.add("db", { "a.b" => "1", "a" => { "b" => "2" } }, flatten: true)
    end.to(raise_error(AwsSecretsManager::EnvConflictError))
  end

  it "does not cache missing optional reads" do
    described_class.config.cache_ttl = 10
    described_class.config.instrumenter = ->(*) { raise "unavailable" }
    client.stub_responses(:get_secret_value, "ResourceNotFoundException")
    expect(described_class.fetch("missing", optional: true)).to(be_nil)
    expect(described_class.fetch_key("missing", "field", optional: true)).to(be_nil)
    expect(described_class.stats[:cache_entries]).to(eq(0))
  end

  it "tracks worker errors without retaining exceptions and stops from within callbacks" do
    expect { described_class.restart_refresh! }.to(raise_error(AwsSecretsManager::ConfigurationError))
    expect(described_class.last_refresh_error).to(be_nil)
    described_class.config.secret("db")
    client.stub_responses(:get_secret_value, "ExpiredTokenException")
    events = Queue.new
    hook = lambda do |_|
      error = described_class.last_refresh_error
      described_class.stop_refresh!
      events << error
    end
    described_class.start_refresh!(interval: 0.01, on_error: hook)
    expect(Timeout.timeout(3) { events.pop }).to(eq(AwsSecretsManager::CredentialsError))
  end
end

RSpec.describe(AwsSecretsManager::Cache) do
  it "discards in-flight results invalidated during fetch" do
    settings = AwsSecretsManager::Config::Configuration.new
    settings.cache_ttl = 10
    key = [{ name: "example" }]
    result = subject.lookup(key, settings) do
      subject.invalidate("example")
      [42]
    end
    expect(result).to(eq([42]))
    expect(subject.stats[:cache_entries]).to(eq(0))
    expect { subject.lookup(key, settings) { subject.lookup(key, settings) } }.to(raise_error(AwsSecretsManager::ConfigurationError))
  end
end
