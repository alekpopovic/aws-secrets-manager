# frozen_string_literal: true

RSpec.describe(AwsSecretsManager::Manager, "read conveniences") do
  let(:manager) { described_class.new(region: "eu-west-1", cache_ttl: 60, client_options: { stub_responses: true }) }
  let(:sdk) { manager.client }

  it "isolates item failures, enforces required reads and hides values" do
    sdk.stub_responses(:get_secret_value, { secret_string: "hidden" }, "AccessDeniedException", "ResourceNotFoundException")
    items = manager.fetch_many(["a", "b", {}, "a"])
    expect(items.map(&:success?)).to(eq([true, false, false, true]))
    expect(items[1].error).to(eq(AwsSecretsManager::AccessDeniedError))
    expect(items.inspect).not_to(include("hidden"))
    expect { manager.fetch!("missing", optional: true) }.to(raise_error(AwsSecretsManager::SecretNotFoundError))
    expect { manager.fetch_many(nil) }.to(raise_error(AwsSecretsManager::ValidationError))
  end

  it "preloads, binds and refreshes a JSON read" do
    manager.config.secret("db", type: :key_value)
    sdk.stub_responses(:get_secret_value, { secret_string: '{"port":"3","x":[1]}' }, { secret_string: '{"port":4}' })
    expect(manager.preload!).to(eq(1))
    db = manager.secret("db")
    expect(db.fetch(:port, cast: :integer)).to(eq(3))
    expect(db.dig("x", 0)).to(eq(1))
    expect(ENV["PORT"]).to(be_nil)
    expect(manager.refresh!("db", type: :key_value)).to(eq("port" => 4))
    expect(sdk.api_requests.size).to(eq(2))
  end

  it "lists only fresh cache metadata" do
    sdk.stub_responses(:get_secret_value, secret_string: "hidden")
    manager.fetch("x")
    expect(manager.cached?("x")).to(be(true))
    expect(manager.cached?("y")).to(be(false))
    expect(manager.cache_info("x").first[:ttl]).to(be_between(0, 60))
    expect(manager.cache_info("x").inspect).not_to(include("hidden"))
  end

  it "casts uncached duplicate-checked hashes after parsing" do
    manager.config.cache_ttl = 0
    manager.config.secret("db", type: :key_value) { |schema| schema.integer(:a) }
    sdk.stub_responses(:get_secret_value, secret_string: '{"a":"2"}')
    expect(manager.fetch_all).to(eq("db" => { "a" => 2 }))
    expect { manager.fetch("x", type: :key_value, schema: {}) }.to(raise_error(AwsSecretsManager::ValidationError))
  end

  it "validates typed schema fields, defaults, custom converters and predicates" do
    manager.config.secret("db", type: :key_value) do |schema|
      schema.integer(:port, default: "42", validate: ->(number) { number.positive? })
      schema.string(:name, required: true)
      schema.field(:token, cast: ->(text) { text.upcase })
      schema.boolean(:ssl)
    end
    sdk.stub_responses(:get_secret_value, { secret_string: '{"name":"demo","token":"x"}' },
      { secret_string: '{"name":"demo","port":0}' }, { secret_string: '{"port":1}' })
    expect(manager.fetch_all["db"]).to(eq("name" => "demo", "port" => 42, "token" => "X"))
    2.times { expect { manager.reload! }.to(raise_error(AwsSecretsManager::InvalidSecretFormatError)) }
    expect { manager.secret("db").fetch("port", cast: ->(*) { raise "private" }) }
      .to(raise_error(AwsSecretsManager::InvalidSecretFormatError))
    expect { manager.config.secret("bad") { |s| s.string("") } }.to(raise_error(AwsSecretsManager::ValidationError))
  end

  it "calls hooks outside the transaction only for changed projections" do
    events = []
    manager.config.secret("one", on_change: ->(keys) { events << keys })
    manager.config.secret("two", on_change: ->(*) { raise "offline" })
    sdk.stub_responses(:get_secret_value, secret_string: "ok")
    manager.load!
    manager.reload!
    expect(events).to(eq([["ONE"]]))
    expect { manager.fetch("x", on_change: false) }.to(raise_error(AwsSecretsManager::ValidationError))
  end
end
