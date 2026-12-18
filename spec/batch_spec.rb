# frozen_string_literal: true

RSpec.describe(AwsSecretsManager, "batch reads") do
  include_context "stubbed AWS"

  before do
    described_class.config.batch = true
    described_class.config.secret("one")
    described_class.config.secret("two", optional: true)
  end

  it "matches unordered results to the requested names" do
    client.stub_responses(:batch_get_secret_value, secret_values: [
      { name: "two", secret_string: "2" }, { name: "one", secret_string: "1" },
    ])
    expect(described_class.fetch_all).to(eq("one" => "1", "two" => "2"))
    expect(client.api_requests.size).to(eq(1))
  end

  it "recognizes optional missing secrets" do
    client.stub_responses(:batch_get_secret_value, secret_values: [{ name: "one", secret_string: "1" }],
      errors: [{ secret_id: "two", error_code: "ResourceNotFoundException" }])
    expect(described_class.load!).to(eq(["ONE"]))
  end

  it "fails closed on access errors" do
    client.stub_responses(:batch_get_secret_value, errors: [{ secret_id: "one", error_code: "AccessDeniedException" }])
    expect { described_class.load! }.to(raise_error(AwsSecretsManager::AccessDeniedError))
  end

  it "falls back to single requests for versioned reads" do
    described_class.reset!
    described_class.config.batch = true
    described_class.config.secret("one", version_stage: "AWSCURRENT")
    described_class.config.secret("two")
    client.stub_responses(:get_secret_value, secret_string: "ok")
    expect(described_class.fetch_all.values).to(eq(["ok", "ok"]))
    expect(client.api_requests.size).to(eq(2))
  end
end
