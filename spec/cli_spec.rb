# frozen_string_literal: true

require "aws_secrets_manager/cli"
require "tempfile"

RSpec.describe(AwsSecretsManager::CLI) do
  let(:manager) { AwsSecretsManager::Manager.new(region: "eu-west-1", client_options: { stub_responses: true }) }
  let(:cli) { described_class.new(manager) }

  it "generates local files, command help and completions safely" do
    Dir.mktmpdir do |dir|
      path = File.join(dir, "config/test.yml")
      expect(cli.run(["init", "--quiet", "-c", path])).to(eq(0))
      expect(cli.run(["init", "--quiet", "-c", path])).to(eq(1))
      expect(cli.run(["validate", "--quiet", "--no-color", "-c", path])).to(eq(0))
      expect(cli.run(["validate", "--quiet", "-c", dir])).to(eq(2))
    end
    expect { cli.run(["schema"]) }.to(output(/additionalProperties/).to_stdout)
    %w[bash zsh fish].each { |shell| expect { cli.run(["completion", shell]) }.to(output(/aws-secrets-manager/).to_stdout) }
    expect(cli.run(["completion", "--quiet", "other"])).to(eq(1))
    expect(cli.run(["completion", "--quiet"])).to(eq(1))
    AwsSecretsManager::Commands::HELP.each_key do |name|
      expect { cli.run([name, "--help"]) }.to(output(/#{name}/).to_stdout)
    end
  end

  it "restricts all AWS command output to safe fields" do
    Tempfile.create do |file|
      file.write("secrets: [{name: demo, type: plaintext}]")
      file.flush
      options = ["-c", file.path, "--json"]
      manager.client.stub_responses(:get_secret_value, secret_string: "private-marker")
      manager.client.stub_responses(:describe_secret, description: "private-marker")
      %w[check diff plan list describe versions doctor].each do |name|
        expect { expect(cli.run([name, *options])).to(eq(0)) }.not_to(output(/private-marker/).to_stdout)
      end
      ENV["DEMO"] = "other"
      expect(cli.run(["check", *options, "--quiet"])).to(eq(1))
      manager.client.stub_responses(:get_secret_value, "AccessDeniedException", "ThrottlingException")
      expect { expect(cli.run(["check", *options])).to(eq(3)) }.to(output(/AccessDeniedError/).to_stderr)
      expect(cli.run(["check", *options, "--quiet"])).to(eq(4))
    end
  end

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
