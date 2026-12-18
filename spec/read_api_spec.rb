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
end
