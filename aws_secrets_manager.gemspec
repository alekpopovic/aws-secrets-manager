# frozen_string_literal: true

require_relative "lib/aws_secrets_manager/version"

Gem::Specification.new do |spec|
  spec.name = "aws-secrets-manager"
  spec.version = AwsSecretsManager::VERSION
  spec.authors = ["Aleksandar Popovic"]
  spec.email = ["aleksandar.popovic@linux.com"]

  spec.summary = "Read AWS Secrets Manager values in Ruby, Rails and Rack"
  spec.description = "Fetch plaintext, binary and JSON secrets or load selected values into ENV."
  spec.homepage = "https://github.com/alekpopovic/aws-secrets-manager"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.3"

  spec.metadata["documentation_uri"] = "https://www.alekpopovic.com/aws-secrets-manager/"
  spec.metadata["bug_tracker_uri"] = "https://github.com/alekpopovic/aws-secrets-manager/issues"
  spec.metadata["source_code_uri"] = "https://github.com/alekpopovic/aws-secrets-manager"
  spec.metadata["changelog_uri"] = "https://github.com/alekpopovic/aws-secrets-manager/blob/main/CHANGELOG.md"

  spec.files = Dir["exe/*", "lib/**/*", "sig/**/*.rbs"].select { |file| File.file?(file) } + %w[README.md CHANGELOG.md LICENSE.txt]
  spec.bindir = "exe"
  spec.executables = ["aws-secrets-manager"]
  spec.require_paths = ["lib"]

  spec.add_dependency("aws-sdk-secretsmanager", "~> 1.108")
end
