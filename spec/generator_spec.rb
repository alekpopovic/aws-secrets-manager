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
