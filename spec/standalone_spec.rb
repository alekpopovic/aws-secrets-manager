# frozen_string_literal: true

require "open3"

RSpec.describe("Standalone usage") do
  it "loads the gem by package name without Rails or Bundler" do
    gem_path = Gem.path.join(File::PATH_SEPARATOR)
    output, status = Bundler.with_unbundled_env do
      Open3.capture2e({ "GEM_PATH" => gem_path }, RbConfig.ruby, "-Ilib", "-raws-secrets-manager",
        "-e", 'abort if defined?(Rails); print AwsSecretsManager::VERSION')
    end
    expect(status.success?).to(be(true), output)
    expect(output).to(eq(AwsSecretsManager::VERSION))
  end
end
