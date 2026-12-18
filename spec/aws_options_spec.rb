# frozen_string_literal: true

RSpec.describe(AwsSecretsManager::Manager, "AWS controls") do
  let(:manager) { described_class.new(region: "eu-west-1", client_options: { stub_responses: true }) }
  let(:sdk) { manager.client }

  it "classifies SDK rejections without leaking SDK messages" do
    sdk.stub_responses(:get_secret_value, "InvalidParameterException", "UnrecognizedClientException")
    expect { manager.fetch("db") }.to(raise_error(AwsSecretsManager::InvalidRequestError))
    expect { manager.fetch("db") }.to(raise_error(AwsSecretsManager::CredentialsError))
  end
end
