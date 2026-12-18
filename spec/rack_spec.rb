# frozen_string_literal: true

require "rack"
require "tempfile"

RSpec.describe(AwsSecretsManager, "Rack startup") do
  include_context "stubbed AWS"

  it "loads environment-specific definitions before the first request" do
    Tempfile.create do |file|
      file.write(<<~YAML)
        production:
          region: eu-central-1
          prefix: APP_
          secrets:
            - name: db
              type: key_value
      YAML
      file.flush
      described_class.configure { |config| config.load_yaml(file.path, environment: :production) }
      client.stub_responses(:get_secret_value, secret_string: '{"host":"localhost"}')
      described_class.load!
      app = Rack::Builder.new do
        run ->(_) { [ENV.key?("APP_HOST") ? 200 : 503, {}, []] }
      end
      expect(Rack::MockRequest.new(app).get("/").status).to(eq(200))
    end
  end

  it "rejects Ruby object tags and preserves the previous configuration" do
    Tempfile.create do |file|
      file.write("--- !ruby/object:Object {}")
      file.flush
      expect { described_class.config.load_yaml(file.path) }.to(raise_error(AwsSecretsManager::ConfigurationError))
      expect(described_class.config.secrets).to(be_empty)
    end
  end
end
