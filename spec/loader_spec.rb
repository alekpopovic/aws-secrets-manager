# frozen_string_literal: true

RSpec.describe(AwsSecretsManager, ".load!") do
  include_context "stubbed AWS"

  it "maps selected flattened fields with a prefix" do
    described_class.configure do |config|
      config.prefix = "APP_"
      config.secret("db", type: :key_value, flatten: true, only: ["db.host"], mapping: { "db.host" => "server" })
    end
    client.stub_responses(:get_secret_value, secret_string: '{"db":{"host":"host","password":"x"}}')
    expect(described_class.validate!).to(be(true))
    expect(described_class.load!).to(eq(["APP_SERVER"]))
    expect(ENV["APP_SERVER"]).to(eq("host"))
  end

  it "refuses to replace other values unless requested" do
    ENV["TEST_TOKEN"] = "existing"
    client.stub_responses(:get_secret_value, secret_string: "new")
    expect { described_class.load!("key", as: "TEST_TOKEN") }.to(raise_error(AwsSecretsManager::EnvConflictError))
    described_class.config.overwrite = true
    described_class.load!("key", as: "TEST_TOKEN")
    expect(ENV["TEST_TOKEN"]).to(eq("new"))
  end

  it "rotates only values still owned by this loader" do
    described_class.config.secret("example")
    client.stub_responses(:get_secret_value, { secret_string: "a" }, { secret_string: "b" })
    described_class.load!
    described_class.reload!
    expect(ENV["EXAMPLE"]).to(eq("b"))
    ENV["EXAMPLE"] = "manual"
    expect { described_class.reload! }.to(raise_error(AwsSecretsManager::EnvConflictError))
  end

  it "rejects invalid configuration" do
    described_class.config.on_conflict = :unknown
    expect { described_class.validate! }.to(raise_error(AwsSecretsManager::ConfigurationError))
  end
end

RSpec.describe(AwsSecretsManager, "ownership") do
  include_context "stubbed AWS"

  it "prevents a different source from replacing an earlier load" do
    client.stub_responses(:get_secret_value, { secret_string: "first" }, { secret_string: "second" })
    described_class.load!("first", as: "SHARED_ENV_KEY")
    expect { described_class.load!("second", as: "SHARED_ENV_KEY") }.to(raise_error(AwsSecretsManager::EnvConflictError))
    expect(ENV["SHARED_ENV_KEY"]).to(eq("first"))
  end
end

RSpec.describe(AwsSecretsManager, "unchanged values") do
  include_context "stubbed AWS"

  it "reports only actual changes" do
    described_class.config.secret("unchanged")
    client.stub_responses(:get_secret_value, secret_string: "same")
    described_class.load!
    expect(described_class.reload!).to(be_empty)
  end
end

RSpec.describe(AwsSecretsManager, "missing fields") do
  include_context "stubbed AWS"

  it "raises before updating or removes only unchanged owned values" do
    described_class.config.secret("demo", type: :key_value)
    client.stub_responses(:get_secret_value, { secret_string: '{"stale":"a","manual":"b"}' },
      { secret_string: '{"replacement":"c"}' })
    described_class.load!
    ENV["MANUAL"] = "custom"
    described_class.config.on_missing = :raise
    expect { described_class.reload! }.to(raise_error(AwsSecretsManager::SecretNotFoundError))
    expect(ENV["REPLACEMENT"]).to(be_nil)
    described_class.config.on_missing = :remove
    described_class.reload!
    expect(ENV.values_at("STALE", "MANUAL", "REPLACEMENT")).to(eq([nil, "custom", "c"]))
  end
end
