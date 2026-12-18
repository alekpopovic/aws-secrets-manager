# frozen_string_literal: true

RSpec.describe(AwsSecretsManager::Manager, "AWS controls") do
  let(:manager) { described_class.new(region: "eu-west-1", client_options: { stub_responses: true }) }
  let(:sdk) { manager.client }

  it "does not fail over a mixed transient and denied batch" do
    manager.config.failover_regions = { "eu-west-1" => "us-east-1" }
    manager.config.batch = true
    %w[a b].each { |id| manager.config.secret(id) }
    sdk.stub_responses(:batch_get_secret_value, errors: [{ secret_id: "a", error_code: "ThrottlingException" },
      { secret_id: "b", error_code: "AccessDeniedException" }])
    expect { manager.fetch_all }.to(raise_error(AwsSecretsManager::AccessDeniedError))
    expect(manager.stats[:aws_requests]).to(eq(1))
  end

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

  it "configures refreshing regional providers explicitly" do
    provider = Aws::Credentials.new("fixture", "fixture")
    expect(Aws::AssumeRoleCredentials).to(receive(:new).with(role_arn: "test", role_session_name: "test",
      region: "eu-west-1").and_return(provider))
    manager.config.assume_role(role_arn: "test", session_name: "test")
    expect(sdk.config.credentials).to(equal(provider))
    expect(manager.client("us-east-1").config.credentials).not_to(equal(provider))
    expect { described_class.new(regional_credentials: { "bad" => provider }) }.to(raise_error(AwsSecretsManager::ConfigurationError))
    expect { manager.config.assume_role(region: nil, role_arn: "x", session_name: "y") }.to(raise_error(AwsSecretsManager::ConfigurationError))
  end

  it "fails over after transient errors and recovers after cooldown" do
    now = 1
    manager.config.clock = -> { now }
    manager.config.circuit_threshold = 1
    manager.config.failover_regions = { "eu-west-1" => "eu-west-2" }
    sdk.stub_responses(:get_secret_value, "ThrottlingException", "AccessDeniedException")
    manager.client("eu-west-2").stub_responses(:get_secret_value, secret_string: "replica")
    2.times { expect(manager.fetch("key")).to(eq("replica")) }
    expect(sdk.api_requests.size).to(eq(1))
    now += 31
    expect { manager.fetch("key") }.to(raise_error(AwsSecretsManager::AccessDeniedError))
    expect { described_class.new(circuit_threshold: -1) }.to(raise_error(AwsSecretsManager::ConfigurationError))
  end

  it "bounds a delayed SDK response" do
    manager.config.operation_timeout = 0.02
    sdk.stub_responses(:get_secret_value, ->(*) { sleep(2) })
    expect { manager.fetch("key") }.to(raise_error(AwsSecretsManager::TransientError))
  end
end
