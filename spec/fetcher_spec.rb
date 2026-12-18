# frozen_string_literal: true

RSpec.describe(AwsSecretsManager, ".fetch") do
  include_context "stubbed AWS"

  it "returns original keys without writing ENV and passes version options" do
    client.stub_responses(:get_secret_value, secret_string: '{"demoPort":1234}')
    result = described_class.fetch("db", type: :key_value, version_stage: "AWSPREVIOUS")
    expect(result).to(eq("demoPort" => 1234))
    expect(ENV["DEMO_PORT"]).to(be_nil)
    expect(client.api_requests.last[:params][:version_stage]).to(eq("AWSPREVIOUS"))
  end

  it "returns binary data unmodified" do
    client.stub_responses(:get_secret_value, secret_binary: "a\0b")
    expect(described_class.fetch("key", type: :binary)).to(eq("a\0b"))
  end

  it "skips only optional missing secrets" do
    client.stub_responses(:get_secret_value, "ResourceNotFoundException")
    expect(described_class.fetch_all([{ name: "missing", type: :plaintext, optional: true }])).to(eq("missing" => nil))
  end

  AwsSecretsManager::Fetcher::ERRORS.each do |code, error|
    it "translates #{code}" do
      client.stub_responses(:get_secret_value, code)
      expect { described_class.fetch("demo") }.to(raise_error(error))
    end
  end

  ["", "[]", "{}", "{sensitive"].each do |value|
    it "rejects invalid objects without exposing the input" do
      client.stub_responses(:get_secret_value, secret_string: value)
      expect { described_class.fetch("db", type: :key_value) }.to(raise_error(AwsSecretsManager::InvalidSecretFormatError) do |error|
        expect(error.full_message).not_to(include("sensitive"))
        expect(error.cause).to(be_nil)
      end)
    end
  end
end

RSpec.describe(AwsSecretsManager, "text encoding") do
  include_context "stubbed AWS"

  it "rejects invalid UTF-8 without returning input" do
    response = Aws::SecretsManager::Types::GetSecretValueResponse.new(secret_string: "private\xff".b)
    allow(client).to(receive(:get_secret_value).and_return(response))
    expect { described_class.fetch("db") }.to(raise_error(AwsSecretsManager::InvalidSecretFormatError, "Invalid UTF-8"))
  end
end
