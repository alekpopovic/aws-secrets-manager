# frozen_string_literal: true

RSpec.describe(AwsSecretsManager::Manager, "AWS controls") do
  let(:manager) { described_class.new(region: "eu-west-1", client_options: { stub_responses: true }) }
  let(:sdk) { manager.client }

  it "classifies SDK rejections without leaking SDK messages" do
    sdk.stub_responses(:get_secret_value, "InvalidParameterException", "UnrecognizedClientException")
    expect { manager.fetch("db") }.to(raise_error(AwsSecretsManager::InvalidRequestError))
    expect { manager.fetch("db") }.to(raise_error(AwsSecretsManager::CredentialsError))
  end

  it "paginates versions and compares current rotation checkpoints" do
    sdk.stub_responses(:list_secret_version_ids, { versions: [{ version_id: "a" }], next_token: "more" },
      { versions: [{ version_id: "b" }] }, "AccessDeniedException")
    expect(manager.versions("db").map { |version| version[:version_id] }).to(eq(["a", "b"]))
    expect { manager.versions("db") }.to(raise_error(AwsSecretsManager::AccessDeniedError))
    sdk.stub_responses(:describe_secret, rotation_enabled: true, version_ids_to_stages: { "a" => ["AWSCURRENT"] })
    expect(manager.changed?("db", version_id: "a")).to(be(false))
    expect(manager.rotation_status("db")).to(include(rotation_enabled: true))
    sdk.stub_responses(:describe_secret, version_ids_to_stages: {})
    expect { manager.changed?("db", version_id: "a") }.to(raise_error(AwsSecretsManager::SecretNotFoundError))
  end
end
