# frozen_string_literal: true

require "json"
require_relative "../lib/aws_secrets_manager/version"

root, report = ARGV
inventory = JSON.parse(File.read(report)).fetch("packages").map do |package|
  [package.fetch("name"), package["versionInfo"]]
end
installed = Dir[File.join(root, "specifications", "*.gemspec")].map do |path|
  spec = Gem::Specification.load(path)
  [spec.name, spec.version.to_s]
end
abort "Missing release gem" unless installed.include?(["aws-secrets-manager", AwsSecretsManager::VERSION])
abort "Missing SDK" unless installed.any? { |name, _| name == "aws-sdk-secretsmanager" }
abort "Incomplete SPDX inventory" unless (installed - inventory).empty?
puts "Verified #{installed.size} installed packages in the SBOM"
