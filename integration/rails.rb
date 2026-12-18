# frozen_string_literal: true

require "rails"
require "aws_secrets_manager"
require "tmpdir"

ENV["RAILS_ENV"] = "test"
Dir.mktmpdir do |root|
  app = Class.new(Rails::Application) do
    config.root = root
    config.eager_load = false
    config.secret_key_base = "a" * 64
    config.logger = Logger.new(File::NULL)
    config.aws_secrets_manager.enabled = true
    config.aws_secrets_manager.region = "eu-west-1"
    config.aws_secrets_manager.client_options = { stub_responses: true }
  end
  app.initialize!
  app.load_generators
  app.load_tasks
  abort "Missing generator" unless Rails::Generators.find_by_namespace("aws_secrets_manager:install")

  events = []
  ActiveSupport::Notifications.subscribe("fetch.aws_secrets_manager") { |*args| events << args.last }
  AwsSecretsManager.config.secret("boot")
  AwsSecretsManager.client.stub_responses(:get_secret_value, secret_string: "private")
  AwsSecretsManager.load!
  abort "Boot failed" unless ENV["BOOT"] == "private" && events.size == 1
  abort "Sensitive event" if events.inspect.include?("private")
  %w[validate list doctor plan health].each { |name| Rake::Task["aws_secrets_manager:#{name}"].invoke }
end
