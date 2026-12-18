# frozen_string_literal: true

require "rails"
require "aws_secrets_manager/railtie"
require "generators/aws_secrets_manager/install_generator"
require "tmpdir"

RSpec.describe(AwsSecretsManager::Generators::InstallGenerator) do
  include_context "stubbed AWS"

  it "generates a working initializer with safe defaults for tests" do
    Dir.mktmpdir do |root|
      described_class.start(["--region=eu-central-1", "--secret=prod/demo"], destination_root: root)
      path = File.join(root, "config/initializers/aws_secrets_manager.rb")
      ENV["RAILS_ENV"] = "test"
      allow(Rails).to(receive(:env).and_return(ActiveSupport::StringInquirer.new("test")))
      %w[AWS_REGION AWS_SECRET_NAME AWS_SECRETS_ENABLED].each { |key| ENV.delete(key) }
      load(path)
      expect(client.api_requests).to(be_empty)
      ENV["AWS_SECRETS_ENABLED"] = "true"
      client.stub_responses(:get_secret_value, secret_string: '{"demo":"ok"}')
      load(path)
      expect(ENV["DEMO"]).to(eq("ok"))
      expect(AwsSecretsManager.config.region).to(eq("eu-central-1"))
      expect(client.api_requests.last[:params][:secret_id]).to(eq("prod/demo"))
    end
  end
end

RSpec.describe(AwsSecretsManager::Generators::InstallGenerator, "YAML") do
  it "renders quoted names, prefixes and cache TTL" do
    Dir.mktmpdir do |root|
      described_class.start(["--yaml", "--strict", "--prefix=APP_", "--cache-ttl=300", "--secret=prod/db", "--region=eu-west-1", "--only", "host"],
        destination_root: root)
      allow(Rails).to(receive(:root).and_return(Pathname.new(root)))
      ENV["AWS_SECRETS_ENABLED"] = "true"
      allow(AwsSecretsManager).to(receive(:load!))
      load(File.join(root, "config/initializers/aws_secrets_manager.rb"))
      expect(AwsSecretsManager.config.strict).to(be(true))
      expect(AwsSecretsManager.config.secrets.first[:only]).to(eq(["host"]))
      expect(AwsSecretsManager.config.prefix).to(eq("APP_"))
      expect(AwsSecretsManager.config.cache_ttl).to(eq(300))
      expect(AwsSecretsManager.config.secrets.first[:name]).to(eq("prod/db"))
    end
  end
end

RSpec.describe(AwsSecretsManager::Railtie) do
  it "respects disabled configuration and reports sanitized events" do
    options = ActiveSupport::OrderedOptions.new
    options.enabled = false
    options.region = "eu-west-1"
    described_class.apply(options)
    expect(AwsSecretsManager.config.region).to(be_nil)
    options.enabled = true
    described_class.apply(options)
    expect(AwsSecretsManager.config.region).to(eq("eu-west-1"))
    allow(Rails).to(receive(:logger).and_return(Logger.new(File::NULL)))
    AwsSecretsManager.config.instrumenter.call(:fetch, count: 1, success: true)
    options.unknown = true
    expect { described_class.apply(options) }.to(raise_error(AwsSecretsManager::ConfigurationError))
  end
end
