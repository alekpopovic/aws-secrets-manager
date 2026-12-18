# frozen_string_literal: true

module AwsSecretsManager
  # Exposes Rails configuration, generators, tasks and notification hooks.
  class Railtie < Rails::Railtie
    config.aws_secrets_manager = ActiveSupport::OrderedOptions.new

    initializer "aws_secrets_manager.configure", before: :load_config_initializers do |app|
      AwsSecretsManager::Railtie.apply(app.config.aws_secrets_manager)
    end

    class << self
      # Apply Rails options before application initializers.
      def apply(options)
        return if options.enabled == false

        AwsSecretsManager.configure do |settings|
          options.except(:enabled).each do |key, value|
            raise ConfigurationError, "Unknown Rails setting" unless Config::Configuration::OPTIONS.include?(key)

            settings.public_send("#{key}=", value)
          end
          settings.instrumenter ||= lambda do |event, **payload|
            ActiveSupport::Notifications.instrument("#{event}.aws_secrets_manager", payload)
            Rails.logger&.debug { "Secrets Manager count=#{payload[:count]} success=#{payload[:success]}" }
          end
        end
      end
    end

    rake_tasks do
      load File.expand_path("../tasks/aws_secrets_manager.rake", __dir__)
    end

    generators do
      require_relative "../generators/aws_secrets_manager/install_generator"
    end
  end
end
