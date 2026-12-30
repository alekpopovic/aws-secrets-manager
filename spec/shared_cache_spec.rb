# frozen_string_literal: true

require "active_support"
require "active_support/cache"
require "active_support/message_encryptor"
require "active_support/core_ext/time"

RSpec.describe(AwsSecretsManager::SharedCache) do
  let(:encryptor) { ActiveSupport::MessageEncryptor.new(SecureRandom.random_bytes(32), cipher: "aes-256-gcm", serializer: :json) }
  let(:store) { ActiveSupport::Cache::MemoryStore.new }
  let(:cache) { described_class.rails(store, namespace: "app-test", encryptor: encryptor) }
  let(:settings) { { client_options: { stub_responses: true }, region: "eu-west-1", cache_ttl: 60 } }
  let(:first) { AwsSecretsManager::Manager.new(shared_cache: cache, **settings) }
  let(:second) { AwsSecretsManager::Manager.new(**settings, shared_cache: cache) }

  it "shares positive JSON and binary entries and isolates caller mutations" do
    first.client.stub_responses(:get_secret_value, { secret_string: '{"private":["value"]}' }, { secret_binary: "\xFF".b })
    first.fetch("db", type: :key_value).fetch("private").clear
    first.fetch("cert", type: :binary)
    expect(second.fetch("db", type: :key_value)).to(eq("private" => ["value"]))
    expect(second.fetch("cert", type: :binary)).to(eq("\xFF".b))
    expect(second.client.api_requests).to(be_empty)
    expect(second.cached?("db")).to(be(false))
    expect(cache.inspect).to(include("[FILTERED]"))
    second.client.stub_responses(:get_secret_value, secret_string: "fresh")
    second.clear_cache!
    expect(second.fetch("db")).to(eq("fresh"))
  end

  it "isolates namespaces, versions, type, region and size policy" do
    first.client.stub_responses(:get_secret_value, secret_string: "old")
    first.fetch("db")
    second.client.stub_responses(:get_secret_value, secret_string: "new")
    expect(second.fetch("db", version_stage: "AWSPREVIOUS")).to(eq("new"))
    second.client("us-east-1").stub_responses(:get_secret_value, secret_string: "other")
    expect(second.fetch("db", region: "us-east-1")).to(eq("other"))
    expect { second.fetch("db", type: :key_value) }.to(raise_error(AwsSecretsManager::InvalidSecretFormatError))
    second.config.shared_cache = described_class.rails(store, namespace: "other", encryptor: encryptor)
    expect(second.fetch("db")).to(eq("new"))
    second.config.shared_cache = cache
    second.config.max_secret_size = 2
    expect { second.fetch("db") }.to(raise_error(AwsSecretsManager::InvalidSecretFormatError))
    second.config.client_options = { stub_responses: true, retry_limit: 1 }
    expect(second.config.shared_cache).to(be_nil)
  end

  it "keeps earlier responses out of a new generation and supports forced preload" do
    first.config.secret("demo")
    first.client.stub_responses(:get_secret_value, lambda { |_|
      second.invalidate!("demo")
      { secret_string: "old" }
    }, { secret_string: "rotated" })
    second.client.stub_responses(:get_secret_value, secret_string: "fresh")
    first.fetch("demo")
    expect(second.fetch("demo")).to(eq("fresh"))
    expect(first.preload!(force: true)).to(eq(1))
    expect(second.fetch("demo")).to(eq("rotated"))
  end

  it "does not retain missing or uncached results" do
    first.client.stub_responses(:get_secret_value, "ResourceNotFoundException", { secret_string: "exists" })
    expect(first.fetch("db", optional: true)).to(be_nil)
    expect(first.fetch("db", optional: true)).to(eq("exists"))
    2.times { first.fetch("other", cache_ttl: 0) }
    expect(first.client.api_requests.size).to(eq(4))
  end

  it "stores ciphertext with a jittered Redis TTL and rejects swapped or corrupt entries" do
    entries = {}
    redis = double("redis")
    allow(redis).to(receive(:get) { |key| entries[key] })
    allow(redis).to(receive(:set) do |key, value, px:|
      entries[key] = value
      expect(px).to(eq(54_000)) unless px == 86_400_000
      "OK"
    end)
    first.config.ttl_jitter = 0.2
    first.config.random = -> { 0.5 }
    first.config.shared_cache = described_class.redis(redis, namespace: "private", encryptor: encryptor)
    first.client.stub_responses(:get_secret_value, { secret_string: "payload-one" }, { secret_string: "payload-two" },
      { secret_string: "fresh" })
    first.fetch("private-db")
    location = entries.keys.last
    expect(first.fetch("private-db")).to(eq("payload-one"))
    first.fetch("private-token")
    other = entries.keys.last
    expect(entries.inspect).not_to(include("private"))
    expect(entries.inspect).not_to(include("payload-"))
    entries[location] = entries[other]
    expect(first.fetch("private-db")).to(eq("fresh"))
    entries[other] = "corrupt"
    expect(first.fetch("private-token")).to(eq("fresh"))
    expect(first.client.api_requests.size).to(eq(4))
  end

  it "falls back to AWS on cache errors and reports failed invalidation without private details" do
    events = []
    first.config.instrumenter = ->(event, **payload) { events << [event, payload] }
    first.client.stub_responses(:get_secret_value, secret_string: "loaded")
    allow(store).to(receive(:read).and_raise("private"))
    expect(first.fetch("db")).to(eq("loaded"))
    allow(store).to(receive(:read).and_call_original)
    allow(encryptor).to(receive(:encrypt_and_sign).and_raise("private"))
    expect(first.fetch("db")).to(eq("loaded"))
    expect(events.map(&:first).count(:shared_cache_error)).to(eq(2))
    expect(events.inspect).not_to(include("private"))
    allow(store).to(receive(:write).and_return(false))
    expect { first.invalidate!("db") }.to(raise_error(AwsSecretsManager::FetchError, /invalidation failed/) do |error|
      expect(error.cause).to(be_nil)
    end)
  end

  it "rejects invalid adapters and incompatible policies" do
    expect { described_class.redis(store, namespace: "", encryptor: nil) }.to(raise_error(AwsSecretsManager::ConfigurationError))
    [{ region: nil }, { stale_if_error: 2 }, { coalesce: true }, { negative_cache_ttl: 1 }, { cache_max_bytes: 10 }].each do |options|
      expect { AwsSecretsManager::Manager.new(**settings.merge(options), shared_cache: cache) }
        .to(raise_error(AwsSecretsManager::ConfigurationError))
    end
  end
end

RSpec.describe(AwsSecretsManager, "rotation checkpoints") do
  include_context "stubbed AWS"

  it "prevents a superseded load from committing a rotated value" do
    client.stub_responses(:get_secret_value, lambda { |_|
      described_class.invalidate!("demo")
      { secret_string: "old" }
    })
    expect { described_class.load!("demo", as: "ASM_ROTATION_TEST") }.to(raise_error(AwsSecretsManager::StaleLoadError))
    expect(ENV).not_to(have_key("ASM_ROTATION_TEST"))
  end

  it "uses metadata to invalidate changed versions and checks all names before eviction" do
    described_class.config.cache_ttl = 60
    described_class.config.secret_prefix = "service"
    client.stub_responses(:get_secret_value, secret_string: "test")
    client.stub_responses(:describe_secret, version_ids_to_stages: { "next" => ["AWSCURRENT"] })
    %w[one two].each { |name| described_class.fetch(name) }
    expect(described_class.invalidate_if_changed!("one", version_id: "next")).to(be_nil)
    expect { described_class.invalidate_many!(["one", ""]) }.to(raise_error(AwsSecretsManager::ValidationError))
    expect { described_class.invalidate_many!([]) }.to(raise_error(AwsSecretsManager::ValidationError))
    expect(described_class.cached?("one")).to(be(true))
    expect(described_class.invalidate_if_changed!("one", version_id: "old")).to(eq("next"))
    expect(described_class.cached?("one")).to(be(false))
    expect(described_class.cached?("two")).to(be(true))
    expect(client.api_requests.last[:params][:secret_id]).to(eq("service/one"))
    described_class.invalidate_many!(%w[one two two])
    expect(described_class.cached?("two")).to(be(false))
  end
end
