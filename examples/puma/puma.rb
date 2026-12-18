# frozen_string_literal: true

require "aws_secrets_manager"

workers 2
preload_app!
AwsSecretsManager.config.secret(ENV.fetch("AWS_SECRET_NAME"), as: "PUMA_TOKEN")
before_worker_boot do
  AwsSecretsManager.after_fork!
  AwsSecretsManager.load!
  AwsSecretsManager.start_refresh!(interval: 300, on_error: ->(error) { warn error.name })
end
before_worker_shutdown { AwsSecretsManager.stop_refresh! }
