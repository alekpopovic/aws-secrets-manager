# frozen_string_literal: true

require "sidekiq"
require "aws_secrets_manager"

Sidekiq.configure_server do |server|
  manager = AwsSecretsManager::Manager.new(region: ENV.fetch("AWS_REGION"))
  manager.config.secret(ENV.fetch("AWS_SECRET_NAME"), as: "WORKER_TOKEN")
  server.on(:startup) do
    manager.load!
    manager.start_refresh!(interval: 300, on_error: ->(error) { server.logger.warn(error.name) })
  end
  server.on(:shutdown) { manager.stop_refresh! }
end
