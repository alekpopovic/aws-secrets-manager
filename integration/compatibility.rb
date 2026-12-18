# frozen_string_literal: true

require "aws_secrets_manager"

# Baseline public operations and keyword setters exported by v2.0.0.
operations = %i[get_secret_value fetch_all load! invalidate! fetch stats reload! clear_cache! validate!
  fetch_key describe exists? client start_refresh! restart_refresh! after_fork! stop_refresh!
  last_refresh_at last_refresh_error refresh_running? config configure reset!]
options = %i[client cache_ttl cache_size region prefix concurrency on_missing protected_keys instrumenter
  overwrite batch client_options instrumentation_error aws_region on_conflict]
manager = AwsSecretsManager::Manager.new
operations.each do |operation|
  [manager, AwsSecretsManager].each { |target| target.public_method(operation) }
end
options.each do |key|
  manager.config.public_method(key)
  manager.config.public_method("#{key}=")
end
%i[secret load_yaml validate! secrets].each { |key| manager.config.public_method(key) }
