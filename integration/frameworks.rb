# frozen_string_literal: true

require "aws_secrets_manager"
require "rack/mock"
ENV["AWS_REGION"] = "eu-west-1"
ENV["AWS_SECRET_NAME"] = "fixture"
Aws.config[:secretsmanager] = { stub_responses: { get_secret_value: { secret_string: "fixture" } } }

case ARGV.fetch(0)
when "sinatra"
  ENV["APP_ENV"] = "test"
  require_relative "../examples/sinatra/app"
  abort unless Rack::MockRequest.new(SecretApp).get("/ready").status == 200
when "puma"
  require "puma"
  require "puma/configuration"
  config = Puma::Configuration.new(config_files: [File.expand_path("../examples/puma/puma.rb", __dir__)])
  config.load
  config.clamp
  config.run_hooks(:before_worker_boot, 0, Puma::LogWriter.stdio)
  abort unless ENV["PUMA_TOKEN"] == "fixture"
  config.run_hooks(:before_worker_shutdown, 0, Puma::LogWriter.stdio)
  abort if AwsSecretsManager.refresh_running?
when "sidekiq"
  require "sidekiq/cli"
  require_relative "../examples/sidekiq/server"
  events = Sidekiq.default_configuration[:lifecycle_events]
  events.fetch(:startup).each(&:call)
  abort unless ENV["WORKER_TOKEN"] == "fixture"
  events.fetch(:shutdown).each(&:call)
else
  abort "Specify a framework"
end
