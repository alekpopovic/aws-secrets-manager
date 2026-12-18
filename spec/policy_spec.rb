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

RSpec.describe(AwsSecretsManager, "reserved names") do
  include_context "stubbed AWS"

  it "protects SDK, Bundler and linker settings" do
    client.stub_responses(:get_secret_value, secret_string: "new")
    %w[AWS_PROFILE GEM_PATH BUNDLE_GEMFILE LD_LIBRARY_PATH].each do |key|
      expect { described_class.load!("db", as: key) }.to(raise_error(AwsSecretsManager::EnvConflictError))
    end
  end
end

RSpec.describe(AwsSecretsManager, "strict exports") do
  include_context "stubbed AWS"

  it "requires a prefix and explicit JSON selections before fetching" do
    described_class.config.strict = true
    expect { described_class.load!("db") }.to(raise_error(AwsSecretsManager::ValidationError))
    described_class.config.prefix = "APP_"
    expect { described_class.load!("db", type: :key_value) }.to(raise_error(AwsSecretsManager::ValidationError))
    expect(client.api_requests).to(be_empty)
    client.stub_responses(:get_secret_value, secret_string: '{"user":"demo"}')
    expect(described_class.load!("db", type: :key_value, only: ["user"])).to(eq(["APP_USER"]))
    described_class.config.strict = "false"
    expect { described_class.validate! }.to(raise_error(AwsSecretsManager::ConfigurationError))
  end
end
