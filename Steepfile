# frozen_string_literal: true

target :api do
  signature "sig"
  library "json", "monitor"
  check "integration/typecheck.rb"
  check "lib/aws_secrets_manager/casting.rb"
  check "lib/aws_secrets_manager/validator.rb"
  check "lib/aws_secrets_manager/parsers.rb"
  check "lib/aws_secrets_manager/cache.rb"
  check "lib/aws_secrets_manager/conflict_detector.rb"
end
