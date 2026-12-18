# frozen_string_literal: true

require "aws_secrets_manager/cli"
require "tempfile"

RSpec.describe(AwsSecretsManager::CLI) do
  let(:manager) { AwsSecretsManager::Manager.new(region: "eu-west-1", client_options: { stub_responses: true }) }
  let(:cli) { described_class.new(manager) }

  it "displays help and version and rejects unknown commands" do
    expect { cli.run(["--help"]) }.to(output(/validate/).to_stdout)
    expect { cli.run(["version"]) }.to(output(/#{Regexp.escape(AwsSecretsManager::VERSION)}/).to_stdout)
    expect { expect(cli.run(["bad"])).to(eq(1)) }.to(output(/ValidationError/).to_stderr)
  end

  it "validates, previews, checks metadata and executes argv without a shell" do
    Tempfile.create do |file|
      file.write("prod:\n  secrets: [{name: demo, type: plaintext}]")
      file.flush
      options = ["-e", "prod", "-c", file.path]
      manager.client.stub_responses(:get_secret_value, secret_string: "private")
      expect { cli.run(["validate", *options]) }.to(output(/valid/).to_stdout)
      expect { cli.run(["list", *options]) }.to(output(/demo/).to_stdout)
      expect { cli.run(["plan", *options]) }.to(output(/DEMO/).to_stdout)
      expect { cli.run(["doctor", *options]) }.to(output(/available/).to_stdout)
      expect { cli.run(["exec", *options]) }.to(output(/ValidationError/).to_stderr)
      expect(cli).to(receive(:exec).with(["app", "app"], "plain argument"))
      expect(cli.run(["exec", *options, "--", "app", "plain argument"])).to(eq(0))
      expect(ENV["DEMO"]).to(eq("private"))
      manager.client.stub_responses(:describe_secret, "ResourceNotFoundException")
      expect { cli.run(["doctor", *options]) }.to(output(/SecretNotFoundError/).to_stderr)
    end
  end
end
