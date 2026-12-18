# frozen_string_literal: true

RSpec.describe(AwsSecretsManager) do
  it "has a version number" do
    expect(AwsSecretsManager::VERSION).not_to(be(nil))
  end
end

RSpec.describe(AwsSecretsManager, ".get_secret_value") do
  include_context "stubbed AWS"

  it "loads plaintext and JSON with a single call from the application" do
    client.stub_responses(:get_secret_value,
      { name: "demo-token", secret_string: "abc" },
      { name: "demo-db", secret_string: '{"demoHost":"server"}' })
    described_class.get_secret_value(secrets: [
      { name: "demo-token", type: AwsSecretsManager::Config::PLAINTEXT },
      { name: "demo-db", type: AwsSecretsManager::Config::KEY_VALUE },
    ])
    expect(ENV.values_at("DEMO_TOKEN", "DEMO_HOST")).to(eq(["abc", "server"]))
  end

  it "rejects missing names before calling AWS" do
    expect { described_class.get_secret_value(secrets: [{ type: "plaintext" }]) }.to(raise_error(AwsSecretsManager::ValidationError))
    expect(client.api_requests).to(be_empty)
  end
end

RSpec.describe(AwsSecretsManager, "input validation") do
  include_context "stubbed AWS"

  it "normalizes string keys" do
    client.stub_responses(:get_secret_value, name: "example", secret_string: "value")
    described_class.get_secret_value("secrets" => [{ "name" => "example", "type" => "plaintext" }])
    expect(ENV["EXAMPLE"]).to(eq("value"))
  end

  it "validates all entries before fetching" do
    [nil, [], [1], [{ name: "ok", type: :plaintext }, { name: "bad", type: :other }]].each do |input|
      expect { described_class.get_secret_value(secrets: input) }.to(raise_error(AwsSecretsManager::ValidationError))
    end
    expect(client.api_requests).to(be_empty)
  end
end
