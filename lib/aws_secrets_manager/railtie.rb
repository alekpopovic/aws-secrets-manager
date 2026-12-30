# frozen_string_literal: true

module AwsSecretsManager
  # Exposes Rails configuration, generators, tasks and notification hooks.
  class Railtie < Rails::Railtie
    config.aws_secrets_manager = ActiveSupport::OrderedOptions.new

    initializer "aws_secrets_manager.configure", before: :load_config_initializers do |app|
      AwsSecretsManager::Railtie.apply(app.config.aws_secrets_manager)
    end

    initializer "aws_secrets_manager.preload", after: :load_config_initializers do |app|
      options = app.config.aws_secrets_manager
      AwsSecretsManager.preload! if options.enabled != false && options.preload
    end

    initializer "aws_secrets_manager.reload" do |app|
      options = app.config.aws_secrets_manager
      next unless options.enabled != false && options.refresh

      app.reloader.before_class_unload { AwsSecretsManager.stop_refresh! }
      app.reloader.to_prepare do
        AwsSecretsManager.start_refresh!(interval: options.refresh.fetch(:interval), on_error: options.refresh.fetch(:on_error), **options.refresh.except(:interval, :on_error)) unless AwsSecretsManager.refresh_running?
      end
    end

    class << self
      # Apply Rails options before application initializers.
      def apply(options)
        return if options.enabled == false

        AwsSecretsManager.configure do |settings|
          if options.config_for
            data = Rails.application.config_for(options.config_for)
            raise ConfigurationError, "Expected a Rails settings mapping" unless data.is_a?(Hash)

            data = data.to_h.deep_stringify_keys
            raise ConfigurationError, "Unknown config_for key" unless (data.keys - %w[region prefix secrets]).empty?

            settings.region = data["region"] if data.key?("region")
            settings.prefix = data["prefix"] if data.key?("prefix")
            Validator.call(data["secrets"]).each { |item| settings.secret(item.fetch(:name), **item.except(:name)) }
          end
          unless [nil, true, false].include?(options.preload)
            raise ConfigurationError, "Expected a boolean preload setting"
          end
          options.except(:enabled, :config_for, :refresh, :preload, :shared_cache).each do |key, value|
            raise ConfigurationError, "Unknown Rails setting" unless Config::Configuration::OPTIONS.include?(key)

            settings.public_send("#{key}=", value)
          end
          settings.shared_cache = options.shared_cache if options.key?(:shared_cache)
          # @type var original: (^(Symbol, **untyped) -> untyped)?
          original = settings.instrumenter
          settings.instrumenter = lambda do |event, **payload|
            ActiveSupport::Notifications.instrument("#{event}.aws_secrets_manager", payload)
            original&.call(event, **payload)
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
