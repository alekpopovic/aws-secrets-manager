# frozen_string_literal: true

require "json"
require "monitor"
require "timeout"
require "aws-sdk-secretsmanager"
require_relative "aws_secrets_manager/errors"
require_relative "aws_secrets_manager/version"

%w[redacted adapters refresh_schedule refresher cache_store single_flight cache shared_cache yaml_loader configuration_validator config client_factory client validator strict_json parsers error_mapper fetcher conflict_detector key_normalizer env_writer projection load_transaction loader casting metadata schema instrumentation batch_planner worker_pool async read_policy batch_fetcher secret_reader read_api get_secret_value manager readiness].each do |file|
  require_relative "aws_secrets_manager/#{file}"
end

# Read AWS secrets directly or import selected fields into the process environment.
module AwsSecretsManager
  # Serializes process-wide ENV changes across managers.
  LOCK = Monitor.new
  @lock = Monitor.new
  @refresh_lock = Monitor.new
  extend Config
  extend Refresh
  extend Client
  extend GetSecretValue
end

require_relative "aws_secrets_manager/railtie" if defined?(Rails::Railtie)
