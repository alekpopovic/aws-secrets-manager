# frozen_string_literal: true

RSpec.describe(AwsSecretsManager, "reconfiguration") do
  include_context "stubbed AWS"

  it "keeps ownership after changing cache settings" do
    described_class.config.secret("probe")
    client.stub_responses(:get_secret_value, { secret_string: "first" }, { secret_string: "second" })
    described_class.load!
    described_class.configure { |settings| settings.cache_ttl = 30 }
    described_class.reload!
    expect(ENV["PROBE"]).to(eq("second"))
  end
end

RSpec.describe(AwsSecretsManager, "projection changes") do
  include_context "stubbed AWS"

  it "keeps one-off fields excluded from the configured projection" do
    client.stub_responses(:get_secret_value, secret_string: '{"host":"a","port":"b"}')
    described_class.config.secret("db", type: :key_value, only: ["host"], prefix: "PROBE_")
    described_class.config.on_missing = :remove
    described_class.load!("db", type: :key_value, prefix: "PROBE_")
    expect(described_class.reload!).to(be_empty)
    expect(ENV["PROBE_PORT"]).to(eq("b"))
  end
end

RSpec.describe(AwsSecretsManager, "one-off arguments") do
  it "rejects options without a name" do
    described_class.config.secret("db")
    expect { described_class.load!(as: "CUSTOM") }.to(raise_error(AwsSecretsManager::ValidationError))
    expect { described_class.load!(type: :plaintext) }.to(raise_error(AwsSecretsManager::ValidationError))
  end
end

RSpec.describe(AwsSecretsManager, "telemetry in rescue") do
  include_context "stubbed AWS"

  it "reports the status of this read" do
    events = []
    described_class.config.instrumenter = ->(event, **data) { events << data[:success] if event == :fetch }
    client.stub_responses(:get_secret_value, secret_string: "ok")
    begin
      raise "unrelated"
    rescue RuntimeError
      described_class.fetch("db")
    end
    expect(events).to(eq([true]))
  end
end
