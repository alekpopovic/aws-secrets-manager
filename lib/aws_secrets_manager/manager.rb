# frozen_string_literal: true

module AwsSecretsManager
  # A separate configuration, client pool, cache and refresh lifecycle. ENV remains shared.
  class Manager
    include Redacted
    include Config
    include Refresh
    include Client
    include GetSecretValue

    def initialize(**options)
      @lock = Monitor.new
      @refresh_lock = Monitor.new
      configure do |settings|
        options.except(:shared_cache).each do |field, value|
          raise ConfigurationError, "Unknown manager option" unless Config::Configuration::OPTIONS.include?(field)

          settings.public_send("#{field}=", value)
        end
        settings.shared_cache = options[:shared_cache] if options.key?(:shared_cache)
        yield settings if block_given?
        settings.validate!
      end
    end
  end
end
