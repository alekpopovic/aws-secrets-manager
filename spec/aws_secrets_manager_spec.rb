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
    expect { described_class.get_secret_value(secrets: [{ type: "plaintext" }]) }.to(raise_error(StandardError))
    expect(client.api_requests).to(be_empty)
  end
end
