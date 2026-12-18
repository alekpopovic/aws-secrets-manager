# frozen_string_literal: true

RSpec.describe(AwsSecretsManager::Manager, "release regressions") do
  let(:manager) { described_class.new(region: "eu-west-1", client_options: { stub_responses: true }) }
  let(:sdk) { manager.client }

  it "reuses immutable settings only for the same configuration revision" do
    snapshot = manager.send(:snapshot)
    expect(snapshot).to(be_frozen)
    expect(manager.send(:snapshot)).to(equal(snapshot))
    manager.config.prefix = "APP_"
    expect(manager.send(:snapshot)).not_to(equal(snapshot))
  end

  it "keeps a stopped worker stopped after a fork but permits explicit restart" do
    manager.config.secret("demo")
    manager.start_refresh!(interval: 60, on_error: ->(*) {})
    manager.stop_refresh!
    manager.after_fork!
    expect(manager.refresh_running?).to(be(false))
    expect(manager.restart_refresh!).to(be(true))
  ensure
    manager.stop_refresh!
  end

  it "discards ENV ownership after direct client changes" do
    sdk.stub_responses(:get_secret_value, secret_string: "one")
    manager.load!("db", as: "ASM_DB")
    manager.config.client = Aws::SecretsManager::Client.new(region: "eu-west-1", stub_responses: true)
    manager.client.stub_responses(:get_secret_value, secret_string: "two")
    expect { manager.load!("db", as: "ASM_DB") }.to(raise_error(AwsSecretsManager::EnvConflictError))
    expect(ENV["ASM_DB"]).to(eq("one"))
  end

  it "preserves a working configuration when validating a proposal fails" do
    before = manager.config
    expect { manager.configure { |c| c.region = "bad" } }.to(raise_error(AwsSecretsManager::ConfigurationError))
    expect { manager.configure { |c| c.secret("") } }.to(raise_error(AwsSecretsManager::ValidationError))
    expect(manager.config).to(equal(before))
  end

  it "detects normalized export collisions before AWS access" do
    manager.config.secret("db", type: :key_value, only: ["dbHost"])
    manager.config.secret("other", as: "db-host")
    expect { manager.validate! }.to(raise_error(AwsSecretsManager::EnvConflictError))
    expect { manager.load! }.to(raise_error(AwsSecretsManager::EnvConflictError))
    expect(sdk.api_requests).to(be_empty)
  end

  it "reports skipped conflicts separately from identical values" do
    manager.config.on_conflict = :skip
    manager.config.secret("demo")
    ENV["DEMO"] = "different"
    sdk.stub_responses(:get_secret_value, secret_string: "ok")
    manager.load!
    expect(manager.health).to(include(status: :degraded, skipped_conflicts: 1))
    ENV["DEMO"] = "ok"
    manager.load!
    expect(manager.health).to(include(status: :healthy, skipped_conflicts: 0))
  end

  it "keeps a lookup prefix out of plaintext exports" do
    manager.config.secret_prefix = "prod"
    sdk.stub_responses(:get_secret_value, name: "prod/token", secret_string: "one")
    expect(manager.load!("token")).to(eq(["TOKEN"]))
    expect(sdk.api_requests.last[:params]).to(eq(secret_id: "prod/token"))
  end

  it "filters internal objects and suppresses parser diagnostics" do
    require "pp"
    require "aws_secrets_manager/cli"
    manager.config.secret("private-marker")
    objects = [manager, manager.config, AwsSecretsManager::CLI.new(manager), AwsSecretsManager::Cache.new,
      AwsSecretsManager::EnvWriter.new, AwsSecretsManager::Fetcher.new(sdk), AwsSecretsManager::ClientFactory.new]
    objects.each do |object|
      expect(object.inspect).to(include("[FILTERED]"))
      expect(object.pretty_inspect).not_to(include("private-marker"))
    end
    sdk.stub_responses(:get_secret_value, secret_string: "{private-marker")
    expect { manager.fetch("db", type: :key_value) }.to(raise_error(AwsSecretsManager::InvalidSecretFormatError) do |error|
      expect(error.full_message).not_to(include("private-marker"))
    end)
  end

  it "validates the full lookup path offline" do
    manager.config.secret("db")
    ["bad prefix", "x" * 2048].each do |prefix|
      manager.config.secret_prefix = prefix
      expect { manager.validate! }.to(raise_error(AwsSecretsManager::ValidationError))
    end
    expect(sdk.api_requests).to(be_empty)
  end

  it "rejects duplicate JSON keys before exporting" do
    sdk.stub_responses(:get_secret_value, secret_string: '{"a":{"x":1,"x":2}}')
    expect { manager.fetch("db", type: :key_value) }.to(raise_error(AwsSecretsManager::InvalidSecretFormatError))
  end

  it "rejects duplicate, oversized and multi-document YAML" do
    require "tempfile"
    ["secrets: []\nsecrets: [{name: db, type: plaintext}]", "a: 1\n---\nb: 2", "x" * 1_048_577].each do |text|
      Tempfile.create do |file|
        file.write(text)
        file.flush
        expect { manager.config.load_yaml(file.path) }.to(raise_error(AwsSecretsManager::ConfigurationError))
      end
    end
  end

  it "rejects unknown SDK options without creating a client" do
    expect { described_class.new(client_options: { retri_limit: 1 }) }.to(raise_error(AwsSecretsManager::ConfigurationError))
  end

  it "allows reads while denying configured, one-off and legacy exports" do
    manager.config.env_enabled = false
    manager.config.secret("demo")
    expect { manager.load! }.to(raise_error(AwsSecretsManager::ConfigurationError))
    expect { manager.load!("db") }.to(raise_error(AwsSecretsManager::ConfigurationError))
    expect { manager.get_secret_value(secrets: [{ name: "demo", type: :plaintext }]) }.to(raise_error(AwsSecretsManager::ConfigurationError))
    sdk.stub_responses(:get_secret_value, secret_string: "value")
    expect(manager.fetch("demo")).to(eq("value"))
  end

  it "subtracts evictions and invalidations from retained bytes" do
    manager.config.cache_size = 1
    manager.config.cache_ttl = 60
    sdk.stub_responses(:get_secret_value, secret_string: "x")
    %w[first b].each { |name| manager.fetch(name) }
    expect(manager.stats[:cached_string_bytes]).to(eq(2))
    manager.invalidate!("b")
    expect(manager.stats[:cached_string_bytes]).to(eq(0))
  end

  it "enforces byte and entry budgets without caching oversized responses" do
    manager.config.cache_ttl = 60
    manager.config.cache_max_bytes = 3
    sdk.stub_responses(:get_secret_value, secret_string: "x")
    %w[a b big].each { |key| manager.fetch(key) }
    expect(manager.stats).to(include(cache_entries: 1, cached_string_bytes: 2, cache_evictions: 1))
  end

  it "caches only explicitly optional missing results when opted in" do
    manager.config.negative_cache_ttl = 5
    sdk.stub_responses(:get_secret_value, "ResourceNotFoundException")
    2.times { expect(manager.fetch("db", optional: true)).to(be_nil) }
    expect { manager.fetch("db") }.to(raise_error(AwsSecretsManager::SecretNotFoundError))
    expect(sdk.api_requests.size).to(eq(2))
  end

  it "shortens TTL using injectable monotonic time and randomness" do
    now = 0
    manager.config.clock = -> { now }
    manager.config.random = -> { 0.5 }
    manager.config.ttl_jitter = 0.4
    manager.config.cache_ttl = 10
    sdk.stub_responses(:get_secret_value, secret_string: "x")
    manager.fetch("db")
    now = 8
    expect(manager.stats[:cache_entries]).to(eq(0))
  end

  it "shares only concurrent zero-TTL reads and returns independent copies" do
    manager.config.coalesce = true
    gate = Queue.new
    ready = Queue.new
    sdk.stub_responses(:get_secret_value, lambda do |_|
      ready << true
      gate.pop
      { secret_string: "one" }
    end, { secret_string: "two" })
    leader = Thread.new { manager.fetch("db") }
    Timeout.timeout(3) { ready.pop }
    follower = Thread.new { manager.fetch("db") }
    Timeout.timeout(3) { Thread.pass until follower.status == "sleep" }
    gate << true
    leader.value.clear
    expect(follower.value).to(eq("one"))
    expect(manager.fetch("db")).to(eq("two"))
  ensure
    gate << true
    [leader, follower].compact.each(&:join)
  end

  it "reuses and releases bounded workers" do
    manager.config.concurrency = 2
    manager.config.reuse_workers = true
    %w[a b c].each { |name| manager.config.secret(name) }
    sdk.stub_responses(:get_secret_value, ->(_) { { secret_string: Thread.current.object_id.to_s } })
    ids = Array.new(5) { manager.fetch_all.values }.flatten.uniq
    expect(ids.size).to(be <= 2)
    manager.close
    expect(Thread.list.map { |thread| thread.object_id.to_s } & ids).to(be_empty)
  ensure
    manager.close
  end
end

RSpec.describe(AwsSecretsManager::SingleFlight) do
  it "rejects recursion and releases waiters on failure" do
    keys = [{ name: "key" }]
    started = Queue.new
    finish = Queue.new
    leader = Thread.new do
      subject.call(keys, 1) do
        started << true
        finish.pop
        raise AwsSecretsManager::TransientError
      end
    rescue AwsSecretsManager::TransientError
      :failed
    end
    started.pop
    expect { subject.call(keys, 0) }.to(raise_error(AwsSecretsManager::FetchError))
    waiter = Thread.new do
      subject.call(keys, 2)
    rescue AwsSecretsManager::TransientError
      :failed
    end
    Timeout.timeout(2) { Thread.pass until waiter.status == "sleep" }
    finish << true
    expect([leader.value, waiter.value]).to(eq([:failed, :failed]))
    expect { subject.call(keys, 1) { subject.call(keys, 1) } }.to(raise_error(AwsSecretsManager::ConfigurationError))
    subject.call(keys, 1) { subject.invalidate("key") }
  ensure
    finish << true
  end
end

RSpec.describe(AwsSecretsManager::WorkerPool) do
  it "supports nested reads and predictable shutdown" do
    pool = described_class.new(1)
    pool.run([1]) { pool.run([2]) { pool.close } }
    expect { pool.run([3]) }.to(raise_error(AwsSecretsManager::StaleLoadError))
  end
end

RSpec.describe(AwsSecretsManager::Manager, "cache properties") do
  it "rejects bad budgets and timing inputs" do
    [{ cache_max_bytes: 0 }, { ttl_jitter: 1 }, { negative_cache_ttl: -1 }].each do |options|
      expect { described_class.new(**options) }.to(raise_error(AwsSecretsManager::ConfigurationError))
    end
  end

  it "discards expired entries while preserving live entries and resizes the pool" do
    now = 0
    manager = described_class.new(region: "eu-west-1", client_options: { stub_responses: true },
      clock: -> { now }, concurrency: 2, reuse_workers: true, batch: true)
    manager.client.stub_responses(:get_secret_value, secret_string: "ok")
    [1, 3, 2].each { |ttl| manager.config.secret("key", cache_ttl: ttl, as: "TEST_#{ttl}") }
    manager.load!
    now = 1
    expect(manager.stats[:cache_entries]).to(eq(2))
    manager.config.concurrency = 3
    manager.load!
    manager.configure { |settings| settings.batch = false }
  ensure
    manager.close
  end
end
