# frozen_string_literal: true

require "sinatra/base"
require "aws_secrets_manager"

# Mount with run SecretApp in config.ru.
class SecretApp < Sinatra::Base
  configure do
    manager = AwsSecretsManager::Manager.new(region: ENV.fetch("AWS_REGION"))
    manager.config.secret(ENV.fetch("AWS_SECRET_NAME"), as: "APP_TOKEN")
    manager.load!
    set :secret_manager, manager
  end

  get "/ready" do
    halt 503 unless settings.secret_manager.health[:status] == :healthy
    "ready"
  end
end
