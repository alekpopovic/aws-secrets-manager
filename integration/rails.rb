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
  require "fileutils"
  FileUtils.mkdir_p(File.join(root, "config"))
  File.write(File.join(root, "config/asm.yml"), "test:\n  secrets: [{name: boot, type: plaintext}]")
  app.config.aws_secrets_manager.config_for = :asm
  app.config.aws_secrets_manager.refresh = { interval: 60, on_error: ->(*) {} }
  app.initialize!
  abort "No polling worker" unless AwsSecretsManager.refresh_running?
  app.reloader.reload!
  abort "Missing restarted worker" unless AwsSecretsManager.refresh_running?
  AwsSecretsManager.stop_refresh!
  app.load_generators
  app.load_tasks
  abort "Missing generator" unless Rails::Generators.find_by_namespace("aws_secrets_manager:install")

  events = []
  ActiveSupport::Notifications.subscribe("fetch.aws_secrets_manager") { |*args| events << args.last }
  abort "Missing config_for" unless AwsSecretsManager.config.secrets.first[:name] == "boot"
  AwsSecretsManager.client.stub_responses(:get_secret_value, secret_string: "private")
  AwsSecretsManager.load!
  abort "Boot failed" unless ENV["BOOT"] == "private" && events.size == 1
  abort "Sensitive event" if events.inspect.include?("private")
  %w[validate list doctor plan health].each { |name| Rake::Task["aws_secrets_manager:#{name}"].invoke }
end
