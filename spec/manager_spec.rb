# frozen_string_literal: true

RSpec.describe(AwsSecretsManager::Manager) do
  it "isolates configuration, credentials and caches" do
    managers = %w[eu-west-1 eu-west-2].map do |region|
      manager = described_class.new(region: region, cache_ttl: 20, client_options: { stub_responses: true })
      manager.client.stub_responses(:get_secret_value, secret_string: region)
      manager
    end
    expect(managers.map { |m| m.fetch("same") }).to(eq(%w[eu-west-1 eu-west-2]))
    expect(AwsSecretsManager.config.region).to(be_nil)
  end
end
