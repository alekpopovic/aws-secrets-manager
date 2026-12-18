# frozen_string_literal: true

require "rubygems/package"
require_relative "../lib/aws_secrets_manager/version"

package = Gem::Package.new(ARGV.fetch(0))
package.verify
spec = package.spec
files = Dir["exe/*", "lib/**/*", "sig/**/*.rbs"].select { |path| File.file?(path) }
files.concat(%w[CHANGELOG.md LICENSE.txt README.md])
abort "Unexpected package contents" unless package.contents.sort == files.sort && spec.executables == ["aws-secrets-manager"]
abort "Version mismatch" unless spec.version.to_s == AwsSecretsManager::VERSION && spec.name == "aws-secrets-manager"
abort "Missing changelog section" unless File.readlines("CHANGELOG.md", chomp: true).any? { |line| line.start_with?("## [#{spec.version}]") }
abort "Unexpected runtime dependencies" unless spec.runtime_dependencies.map(&:name) == ["aws-sdk-secretsmanager"]
puts "Verified #{spec.full_name}"
