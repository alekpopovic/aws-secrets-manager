# frozen_string_literal: true

require "simplecov"
SimpleCov.start do
  coverage :branch, minimum: ENV["COVERAGE_GATE"] ? 95 : 0
  coverage :line, minimum: ENV["COVERAGE_GATE"] ? 95 : 0
  skip "/spec/"
  cover "lib/**/*.rb"
end

require "aws_secrets_manager"

RSpec.configure do |config|
  config.example_status_persistence_file_path = ".rspec_status"
  config.disable_monkey_patching!
  config.order = :random
  config.around do |example|
    original = ENV.to_h
    example.run
  ensure
    ENV.replace(original)
    AwsSecretsManager.reset!
  end
end

RSpec.shared_context("stubbed AWS") do
  let(:client) { Aws::SecretsManager::Client.new(region: "eu-west-1", stub_responses: true) }

  before do
    allow(AwsSecretsManager).to(receive(:client).and_return(client))
  end
end
