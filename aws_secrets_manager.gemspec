# frozen_string_literal: true

require_relative "lib/aws_secrets_manager/version"

Gem::Specification.new do |spec|
  spec.name = "aws-secrets-manager"
  spec.version = AwsSecretsManager::VERSION
  spec.authors = ["Aleksandar Popovic"]
  spec.email = ["aleksandar.popovic@linux.com"]

  spec.summary = "Aws Secrets Manager gem for Rails and all Rack apps"
  spec.description = "Support multiple plaintext and key-value aws secrets"
  spec.homepage = "https://github.com/alekpopovic/aws-secrets-manager"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.0.0"

  spec.metadata["source_code_uri"] = "https://github.com/alekpopovic/aws-secrets-manager"
  spec.metadata["changelog_uri"] = "https://github.com/alekpopovic/aws-secrets-manager/blob/main/CHANGELOG.md"

  spec.files = Dir["lib/**/*"].select { |file| File.file?(file) } + %w[README.md CHANGELOG.md LICENSE.txt]
  spec.require_paths = ["lib"]

  spec.add_dependency("aws-sdk-secretsmanager", "~> 1.108")
end
