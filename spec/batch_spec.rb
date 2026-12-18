# frozen_string_literal: true

RSpec.describe(AwsSecretsManager, "batch reads") do
  include_context "stubbed AWS"

  before do
    described_class.config.batch = true
    described_class.config.secret("one")
    described_class.config.secret("two", optional: true)
  end

  it "matches unordered results to the requested names" do
    client.stub_responses(:batch_get_secret_value, secret_values: [
      { name: "two", secret_string: "2" }, { name: "one", secret_string: "1" },
    ])
    expect(described_class.fetch_all).to(eq("one" => "1", "two" => "2"))
    expect(client.api_requests.size).to(eq(1))
  end

  it "recognizes optional missing secrets" do
    client.stub_responses(:batch_get_secret_value, secret_values: [{ name: "one", secret_string: "1" }],
      errors: [{ secret_id: "two", error_code: "ResourceNotFoundException" }])
    expect(described_class.load!).to(eq(["ONE"]))
  end

  it "fails closed on access errors" do
    client.stub_responses(:batch_get_secret_value, errors: [{ secret_id: "one", error_code: "AccessDeniedException" }])
    expect { described_class.load! }.to(raise_error(AwsSecretsManager::AccessDeniedError))
  end

  it "falls back to single requests for versioned reads" do
    described_class.reset!
    described_class.config.batch = true
    described_class.config.secret("one", version_stage: "AWSCURRENT")
    described_class.config.secret("two")
    client.stub_responses(:get_secret_value, secret_string: "ok")
    expect(described_class.fetch_all.values).to(eq(["ok", "ok"]))
    expect(client.api_requests.size).to(eq(2))
  end
end

RSpec.describe(AwsSecretsManager::Manager, "regional batches") do
  it "groups by region in batches of 20 and preserves order" do
    regions = %w[eu-west-1 eu-west-2]
    manager = described_class.new(batch: true, concurrency: 2, client_options: { stub_responses: true })
    regions.each do |region|
      manager.client(region).stub_responses(:batch_get_secret_value, lambda do |ctx|
        { secret_values: ctx.params[:secret_id_list].reverse.map { |name| { name: name, secret_string: region } } }
      end)
    end
    44.times { |i| manager.config.secret("item-#{i}", region: regions[i % 2]) }
    expect(manager.fetch_all.values).to(eq(regions * 22))
    expect(manager.stats[:aws_requests]).to(eq(4))
  end

  it "fails on an incomplete response" do
    manager = described_class.new(batch: true, region: "eu-west-1", client_options: { stub_responses: true })
    %w[a b].each { |id| manager.config.secret(id) }
    expect { manager.fetch_all }.to(raise_error(AwsSecretsManager::FetchError))
  end
end
