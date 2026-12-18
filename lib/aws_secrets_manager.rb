# frozen_string_literal: true

require "json"
require "monitor"
require "aws-sdk-secretsmanager"
require_relative "aws_secrets_manager/errors"
require_relative "aws_secrets_manager/version"

%w[redacted refresher cache config client_factory client validator parsers fetcher conflict_detector env_writer loader metadata instrumentation batch_fetcher get_secret_value manager].each do |file|
  require_relative "aws_secrets_manager/#{file}"
end

# Read AWS secrets directly or import selected fields into the process environment.
module AwsSecretsManager
  # Serializes configuration snapshots and process-wide ENV changes.
  LOCK = Monitor.new
  extend Config
  extend Refresh
  extend Client
  extend GetSecretValue
end

require_relative "aws_secrets_manager/railtie" if defined?(Rails::Railtie)
