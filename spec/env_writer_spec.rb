# frozen_string_literal: true

RSpec.describe(AwsSecretsManager::EnvWriter) do
  it "converts numbers and booleans and normalizes keys" do
    subject.add("db", { "db.port" => 5432, "demo/test Url" => true, "demoHTTPServer" => false })
    subject.write(overwrite: false)
    expect(ENV.values_at("DB_PORT", "DEMO_TEST_URL", "DEMO_HTTP_SERVER")).to(eq(["5432", "true", "false"]))
  end

  it "rejects collisions" do
    subject.add("demo-test", "v")
    expect { subject.add("demoTest", "x") }.to(raise_error(AwsSecretsManager::EnvConflictError))
  end

  it "can skip or reject existing keys" do
    ENV["EXAMPLE"] = "old"
    subject.add("example", "new")
    expect { subject.write(overwrite: false) }.to(raise_error(AwsSecretsManager::EnvConflictError))
    subject.write(overwrite: false, on_conflict: :skip)
    expect(ENV["EXAMPLE"]).to(eq("old"))
  end

  it "restores changed keys if a write fails" do
    subject.add("example", "test")
    allow(ENV).to(receive(:update) do |values|
      ENV["EXAMPLE"] = values["EXAMPLE"]
      raise ArgumentError
    end)
    expect { subject.write(overwrite: true) }.to(raise_error(AwsSecretsManager::InvalidSecretFormatError))
    expect(ENV["EXAMPLE"]).to(be_nil)
  end
end

RSpec.describe(AwsSecretsManager, "failed loads") do
  include_context "stubbed AWS"

  [nil, [], "x\0y", { "nested" => "test" }].each do |bad|
    it "leaves the environment unchanged for #{bad.inspect}" do
      client.stub_responses(:get_secret_value, { secret_string: "new" },
        { secret_string: JSON.generate("bad" => bad) })
      ENV["FIRST"] = "old"
      expect do
        described_class.get_secret_value(secrets: [{ name: "first", type: :plaintext }, { name: "db", type: :key_value }])
      end.to(raise_error(AwsSecretsManager::InvalidSecretFormatError))
      expect(ENV["FIRST"]).to(eq("old"))
    end
  end
end

RSpec.describe(AwsSecretsManager, "protected keys") do
  include_context "stubbed AWS"

  it "blocks creation even with overwrite enabled" do
    ENV.delete("RUBYOPT")
    described_class.config.overwrite = true
    client.stub_responses(:get_secret_value, secret_string: "demo")
    expect { described_class.load!("demo", as: "rubyopt") }.to(raise_error(AwsSecretsManager::EnvConflictError))
    expect(ENV).not_to(have_key("RUBYOPT"))
  end
end

RSpec.describe(AwsSecretsManager::Redacted) do
  it "redacts internal state in diagnostics" do
    writer = AwsSecretsManager::EnvWriter.new
    writer.add("db", "private-value")
    [writer, AwsSecretsManager.config, AwsSecretsManager::Cache.new].each do |object|
      expect(object.inspect).to(include("[FILTERED]"))
      expect(object.inspect).not_to(include("private-value"))
    end
  end
end

RSpec.describe(AwsSecretsManager::EnvWriter) do
  it "normalizes every acronym, repeated separator and word boundary" do
    subject.add("HTTPServerXMLParser---apiKeyName", "1")
    subject.add("Z", "2")
    expect(subject.write(overwrite: true)).to(eq("HTTP_SERVER_XML_PARSER_API_KEY_NAME" => "1", "Z" => "2"))
  end

  it "rejects keys starting with digits with a sanitized message" do
    expect { subject.add("0demo", "private") }.to(raise_error(AwsSecretsManager::InvalidSecretFormatError, "Invalid environment key"))
  end
end
