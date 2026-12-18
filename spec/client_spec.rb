# frozen_string_literal: true

RSpec.describe(AwsSecretsManager, ".client") do
  it "reuses SDK clients per region and resets them after configuration" do
    described_class.configure do |config|
      config.aws_region = "eu-west-1"
      config.client_options = { stub_responses: true, retry_limit: 1 }
    end
    first = described_class.client
    expect(described_class.client).to(equal(first))
    expect(described_class.client("eu-central-1").config.region).to(eq("eu-central-1"))
    described_class.configure { |config| config.region = "eu-west-2" }
    expect(described_class.client.config.region).to(eq("eu-west-2"))
    described_class.reset!
    expect(described_class.config.region).to(be_nil)
  end

  it "accepts a supplied client" do
    custom = Aws::SecretsManager::Client.new(region: "eu-west-1", stub_responses: true)
    described_class.configure { |config| config.client = custom }
    expect(described_class.client).to(equal(custom))
  end
end

RSpec.describe(AwsSecretsManager, "repeated configuration") do
  it "registers identical definitions only once" do
    2.times { described_class.configure { |config| config.secret("same") } }
    expect(described_class.config.secrets.size).to(eq(1))
  end
end
