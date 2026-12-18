# frozen_string_literal: true

require "tempfile"

RSpec.describe(AwsSecretsManager::Manager, "additional failure boundaries") do
  let(:manager) { described_class.new(region: "eu-west-1", client_options: { stub_responses: true }) }
  let(:sdk) { manager.client }

  it "handles network and partial batch failures without writing" do
    manager.config.batch = true
    manager.config.secret("first")
    manager.config.secret("second")
    sdk.stub_responses(:batch_get_secret_value, "AccessDeniedException",
      { secret_values: [{ name: "first", secret_string: "ok" }],
        errors: [{ secret_id: "second", error_code: "InternalServiceError" }] })
    expect { manager.load! }.to(raise_error(AwsSecretsManager::AccessDeniedError))
    expect { manager.load! }.to(raise_error(AwsSecretsManager::TransientError))
    expect(ENV["FIRST"]).to(be_nil)
    outage = Seahorse::Client::NetworkingError.new(IOError.new("failed"))
    allow(sdk).to(receive(:list_secret_version_ids).and_raise(outage))
    expect { manager.versions("first") }.to(raise_error(AwsSecretsManager::TransientError))
    allow(Aws::AssumeRoleCredentials).to(receive(:new).and_raise(outage))
    expect { manager.config.assume_role(role_arn: "arn", session_name: "test") }.to(raise_error(AwsSecretsManager::CredentialsError))
  end

  it "rejects invalid handlers and checks both YAML boundaries" do
    manager.config.secret("db")
    expect { manager.start_refresh!(interval: 1, on_error: nil) }.to(raise_error(AwsSecretsManager::ConfigurationError))
    ["region: eu-west-1", "[" * 65 + "]" * 65].each do |yaml|
      Tempfile.create do |file|
        file.write(yaml)
        file.flush
        expect { manager.config.load_yaml(file.path) }.to(raise_error(AwsSecretsManager::ConfigurationError))
      end
    end
  end

  it "reports SDK retry counts on responses" do
    response = Struct.new(:context, :name, :secret_string).new(Struct.new(:retries).new(2), "db", "item")
    allow(sdk).to(receive(:get_secret_value).and_return(response))
    events = []
    manager.config.instrumenter = ->(event, **data) { events << [event, data[:count]] }
    expect(manager.fetch_many([{ name: "db", type: :plaintext }]).first.value).to(eq("item"))
    expect(events).to(include([:retry, 2]))
  end

  it "keeps transient failures below the breaker threshold and enforces elapsed budgets" do
    manager.config.circuit_threshold = 2
    sdk.stub_responses(:get_secret_value, "ThrottlingException", { secret_string: "ok" })
    expect { manager.fetch("demo") }.to(raise_error(AwsSecretsManager::TransientError))
    expect(manager.fetch("demo")).to(eq("ok"))
    manager.config.operation_timeout = 1.0e-12
    expect { manager.fetch("demo") }.to(raise_error(AwsSecretsManager::TransientError))
  end
end
