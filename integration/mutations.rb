# frozen_string_literal: true

require "open3"

targets = %w[AwsSecretsManager::Cache#invalidate AwsSecretsManager::Validator#string? AwsSecretsManager::ConflictDetector#classify AwsSecretsManager::RefreshSchedule#delay AwsSecretsManager::RefreshSchedule#backoff AwsSecretsManager::RefreshSchedule#reset]
output, status = Open3.capture2e("bundle", "exec", "mutant", "run", "--usage", "opensource", "-j", "2",
  "-I", "lib", "-r", "aws_secrets_manager", "--integration", "rspec", *targets)
puts output
score = output[/^Coverage:\s+([\d.]+)%/, 1]
abort "Incomplete mutation run" unless [0, 1].include?(status.exitstatus) && output.match?(/^Subjects:\s+6$/) &&
  output.match?(/^Timeouts:\s+0$/) && output[/^Results:\s+(\d+)/, 1].to_i.positive? &&
  output[/^Results:\s+(\d+)/, 1] == output[/^Mutations:\s+(\d+)/, 1]
abort "Mutation score below 98%" unless score && score.to_f >= 98
