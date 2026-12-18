# frozen_string_literal: true

require "rack"
require "tempfile"

RSpec.describe(AwsSecretsManager, "Rack startup") do
  include_context "stubbed AWS"

  it "serves local status only on its configured Rack path" do
    request = Rack::MockRequest.new(AwsSecretsManager::Readiness.new(->(_) { [404, {}, []] }))
    expect(request.get("/other").status).to(eq(404))
    expect(request.get("/ready").status).to(eq(503))
    described_class.config.secret("db")
    client.stub_responses(:get_secret_value, secret_string: "private")
    described_class.load!
    response = request.get("/ready")
    expect(response.status).to(eq(200))
    expect(response.body).not_to(include("private"))
    expect(client.api_requests.size).to(eq(1))
  end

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
