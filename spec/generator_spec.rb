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

RSpec.describe(AwsSecretsManager::Railtie, "config_for") do
  it "normalizes Rails options and rejects missing or unknown data" do
    app = double("Rails app")
    allow(Rails).to(receive(:application).and_return(app))
    options = ActiveSupport::OrderedOptions.new
    options.config_for = :asm
    allow(app).to(receive(:config_for).and_return(nil, { typo: 1 }, { region: "eu-west-1", prefix: "APP_",
      secrets: [{ name: "db", type: "plaintext" }] }))
    2.times { expect { described_class.apply(options) }.to(raise_error(AwsSecretsManager::ConfigurationError)) }
    original = double("collector")
    expect(original).to(receive(:call))
    options.instrumenter = original
    described_class.apply(options)
    AwsSecretsManager.config.instrumenter.call(:fetch, count: 1, success: true)
    expect(AwsSecretsManager.config.secrets.first[:name]).to(eq("db"))
  end
end

RSpec.describe(AwsSecretsManager::Railtie, "reload hooks") do
  it "warms the cache only when explicitly enabled" do
    options = ActiveSupport::OrderedOptions.new
    options.preload = "false"
    expect { described_class.apply(options) }.to(raise_error(AwsSecretsManager::ConfigurationError))
    options.preload = true
    app = double("app", config: double("settings", aws_secrets_manager: options))
    hook = described_class.initializers.find { |item| item.name == "aws_secrets_manager.preload" }
    expect(AwsSecretsManager).to(receive(:preload!).once)
    hook.run(app)
    options.enabled = false
    hook.run(app)
  end

  it "registers hooks only when requested and avoids duplicate workers" do
    callbacks = {}
    reloader = double("reloader")
    allow(reloader).to(receive(:before_class_unload) { |&block| callbacks[:stop] = block })
    allow(reloader).to(receive(:to_prepare) { |&block| callbacks[:start] = block })
    options = ActiveSupport::OrderedOptions.new
    options.config_for = :asm
    app = double("app", config: double("settings", aws_secrets_manager: options), reloader: reloader,
      config_for: { secrets: [{ name: "test", type: "plaintext" }] })
    allow(Rails).to(receive(:application).and_return(app))
    hooks = described_class.initializers.select { |item| item.name.to_s.start_with?("aws_secrets_manager.") }
    initialize_app = -> { hooks.each { |item| item.run(app) } }
    initialize_app.call
    options.enabled = false
    initialize_app.call
    expect(callbacks).to(be_empty)
    options.enabled = true
    options.refresh = { interval: 60, on_error: ->(*) {} }
    initialize_app.call
    2.times { callbacks.fetch(:start).call }
    expect(AwsSecretsManager.refresh_running?).to(be(true))
    callbacks.fetch(:stop).call
    expect(AwsSecretsManager.refresh_running?).to(be(false))
  end
end

RSpec.describe(AwsSecretsManager::Generators::InstallGenerator, "strict") do
  it "refuses strict startup without a selection" do
    generator = described_class.new([], strict: true)
    expect { generator.create_initializer }.to(raise_error(Thor::Error))
  end
end
