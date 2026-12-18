# frozen_string_literal: true

RSpec.describe(AwsSecretsManager, "AWS prefix") do
  include_context "stubbed AWS"

  it "resolves direct, configured and metadata reads while preserving ARNs" do
    described_class.config.secret_prefix = "prod/app/"
    described_class.config.secret("db")
    client.stub_responses(:get_secret_value, secret_string: "ok")
    expect(described_class.fetch_all).to(eq("db" => "ok"))
    described_class.exists?("/db")
    arn = "arn:aws:secretsmanager:eu-west-1:123456789012:secret:db-123456"
    described_class.fetch(arn)
    expect(client.api_requests.map { |request| request[:params][:secret_id] }).to(eq(["prod/app/db", "prod/app/db", arn]))
    described_class.config.secret_prefix = nil
    expect { described_class.validate! }.to(raise_error(AwsSecretsManager::ConfigurationError))
  end
end
