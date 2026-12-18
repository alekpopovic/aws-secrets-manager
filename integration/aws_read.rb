# frozen_string_literal: true

require "aws_secrets_manager"

# Deliberately read one explicitly identified test secret. No discovery or writes.
profile = ENV.fetch("ASM_TEST_PROFILE")
region = ENV.fetch("ASM_TEST_REGION")
arn = ENV.fetch("ASM_TEST_SECRET_ARN")
abort "Specify the matching region and a full test ARN" unless arn.match?(/\Aarn:aws[a-z0-9-]*:secretsmanager:#{Regexp.escape(region)}:\d{12}:secret:.+/)
abort "An explicit profile is required" if profile.strip.empty?

manager = AwsSecretsManager::Manager.new(region: region, client_options: {
  credentials: Aws::SharedCredentials.new(profile_name: profile),
})
manager.fetch(arn)
puts "Read-only Secrets Manager check passed"
