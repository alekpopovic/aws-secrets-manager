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
