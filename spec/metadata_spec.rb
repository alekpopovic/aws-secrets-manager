# frozen_string_literal: true

RSpec.describe(AwsSecretsManager, "metadata and JSON fields") do
  include_context "stubbed AWS"

  it "reads individual fields with their original types" do
    client.stub_responses(:get_secret_value, secret_string: '{"enabled":false}')
    expect(described_class.fetch_key("db", "enabled")).to(be(false))
    expect { described_class.fetch_key("db", "missing") }.to(raise_error(AwsSecretsManager::SecretNotFoundError))
  end

  it "uses metadata for presence checks and propagates permission errors" do
    client.stub_responses(:describe_secret, { name: "demo" }, { name: "demo" }, "ResourceNotFoundException", "AccessDeniedException")
    expect(described_class.describe("demo")[:name]).to(eq("demo"))
    expect(described_class.exists?("demo")).to(be(true))
    expect(described_class.exists?("demo")).to(be(false))
    expect { described_class.exists?("demo") }.to(raise_error(AwsSecretsManager::AccessDeniedError))
  end
end
