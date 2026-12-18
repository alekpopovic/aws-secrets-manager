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

RSpec.describe(AwsSecretsManager, "resource limits") do
  include_context "stubbed AWS"

  it "enforces bytes, depth and key count before writes" do
    client.stub_responses(:get_secret_value, secret_string: '{"sampleA":{"test":1},"sampleB":2}')
    settings = described_class.config
    settings.max_secret_size = 2
    expect { described_class.fetch("db") }.to(raise_error(AwsSecretsManager::InvalidSecretFormatError))
    settings.max_secret_size = 256
    settings.max_json_depth = 1
    expect { described_class.fetch("db", type: :key_value) }.to(raise_error(AwsSecretsManager::InvalidSecretFormatError))
    settings.max_json_depth = 5
    settings.max_env_keys = 1
    expect { described_class.load!("db", type: :key_value, flatten: true) }.to(raise_error(AwsSecretsManager::InvalidSecretFormatError))
    expect(ENV["SAMPLE_B"]).to(be_nil)
  end

  it "rejects malformed limits, invalid field names and impossible conversions" do
    { max_secret_size: 0, cache_wait_timeout: -1, stale_if_error: -1 }.each do |option, value|
      expect { AwsSecretsManager::Manager.new(**{ option => value }) }.to(raise_error(AwsSecretsManager::ConfigurationError))
    end
    expect { described_class.load!("x", as: "") }.to(raise_error(AwsSecretsManager::ValidationError))
    client.stub_responses(:get_secret_value, secret_string: '{"a":false,"b":"1e999","c":[]}')
    { a: :integer, b: :float, c: :string }.each do |field, cast|
      expect { described_class.fetch_key("test", field, cast: cast) }.to(raise_error(AwsSecretsManager::InvalidSecretFormatError))
    end
  end
end
