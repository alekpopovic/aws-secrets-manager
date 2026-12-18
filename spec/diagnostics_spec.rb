# frozen_string_literal: true

RSpec.describe(AwsSecretsManager, "preview") do
  include_context "stubbed AWS"

  it "reports each operation without values or ENV changes" do
    described_class.config.secret("db", type: :key_value)
    described_class.config.on_missing = :remove
    client.stub_responses(:get_secret_value, { secret_string: '{"oldKey":"x","sameKey":"y","goneKey":"z"}' },
      { secret_string: '{"oldKey":"private","sameKey":"y","blockedKey":"x","newKey":"z"}' })
    described_class.load!
    ENV["BLOCKED_KEY"] = "other"
    original = ENV.to_h
    expect(described_class.plan).to(eq(create: ["NEW_KEY"], update: ["OLD_KEY"], skip: ["SAME_KEY"],
      conflicts: ["BLOCKED_KEY"], remove: ["GONE_KEY"]))
    expect(ENV.to_h).to(eq(original))
  end
end

RSpec.describe(AwsSecretsManager, "health") do
  include_context "stubbed AWS"

  it "reports the last configured load without making requests" do
    described_class.config.secret("health")
    expect(described_class.health[:status]).to(eq(:unloaded))
    expect(client.api_requests).to(be_empty)
    client.stub_responses(:get_secret_value, secret_string: "ok")
    described_class.load!
    expect(described_class.health).to(include(status: :healthy, configured_secrets: 1, loaded_secrets: 1))
    expect(client.api_requests.size).to(eq(1))
  end
end

RSpec.describe(AwsSecretsManager, "operation events") do
  include_context "stubbed AWS"

  it "emits batch, load, reload, conflict and eviction without credentials" do
    events = []
    cfg = described_class.config
    cfg.batch = true
    cfg.cache_ttl = 60
    cfg.cache_size = 1
    cfg.instrumenter = ->(event, **data) { events << [event, data] }
    %w[first second].each { |name| cfg.secret(name) }
    client.stub_responses(:batch_get_secret_value, secret_values: %w[first second].map { |name| { name: name, secret_string: "private" } })
    ENV["FIRST"] = "other"
    expect { described_class.reload! }.to(raise_error(AwsSecretsManager::EnvConflictError))
    expect(events.map(&:first)).to(include(:batch_fetch, :cache_eviction, :load, :conflict, :reload))
    expect(events.inspect).not_to(include("private", "first"))
  end
end
