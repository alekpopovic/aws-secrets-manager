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

RSpec.describe(AwsSecretsManager, "typed fields") do
  include_context "stubbed AWS"

  it "uses strict casts and masks malformed values" do
    client.stub_responses(:get_secret_value, secret_string: '{"a":"123","b":"false","c":"[1]","d":"private","e":1}')
    { integer: ["a", 123], float: ["a", 123.0], boolean: ["b", false], array: ["c", [1]],
      json: ["c", [1]], string: ["e", "1"] }.each do |cast, (key, expected)|
      expect(described_class.fetch_key("db", key, cast: cast)).to(eq(expected))
    end
    [:integer, :float, :boolean, :array, :json].each do |cast|
      expect { described_class.fetch_key("db", "d", cast: cast) }.to(raise_error(AwsSecretsManager::InvalidSecretFormatError) do |error|
        expect(error.full_message).not_to(include("private"))
      end)
    end
    expect { described_class.fetch_key("db", "e", cast: :array) }.to(raise_error(AwsSecretsManager::InvalidSecretFormatError))
    expect { described_class.fetch_key("db", "e", cast: :unknown) }.to(raise_error(AwsSecretsManager::ValidationError))
  end
end

RSpec.describe(AwsSecretsManager, "paths") do
  include_context "stubbed AWS"

  it "propagates client lookup errors even when a field default is set" do
    allow(client).to(receive(:get_secret_value).and_raise(KeyError, "client configuration"))
    expect { described_class.dig("db", :port, default: 123) }.to(raise_error(KeyError, "client configuration"))
  end

  it "distinguishes missing fields, nulls and invalid paths" do
    client.stub_responses(:get_secret_value, secret_string: '{"nested":[{"port":"123"},null]}')
    expect(described_class.dig("db", :nested, 0, :port, cast: :integer)).to(eq(123))
    expect(described_class.dig("db", :nested, 1)).to(be_nil)
    expect { described_class.dig("db", :nested, 9) }.to(raise_error(AwsSecretsManager::SecretNotFoundError))
    expect { described_class.dig("db", :nested, "x") }.to(raise_error(AwsSecretsManager::ValidationError))
    expect { described_class.dig("db", :nested, 1, :x) }.to(raise_error(AwsSecretsManager::InvalidSecretFormatError))
    expect { described_class.dig("db") }.to(raise_error(AwsSecretsManager::ValidationError))
  end
end

RSpec.describe(AwsSecretsManager, "field defaults") do
  include_context "stubbed AWS"

  it "uses defaults for missing fields and optional secrets only" do
    client.stub_responses(:get_secret_value, { secret_string: '{"enabled":false}' }, "ResourceNotFoundException", "AccessDeniedException")
    expect(described_class.fetch_key("db", "missing", default: 123)).to(eq(123))
    expect(described_class.fetch_key("db", "missing", optional: true, default: false)).to(be(false))
    expect { described_class.fetch_key("db", "missing", default: nil) }.to(raise_error(AwsSecretsManager::AccessDeniedError))
  end
end
