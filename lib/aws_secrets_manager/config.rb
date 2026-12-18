# frozen_string_literal: true

module AwsSecretsManager
  module Config
    PLAINTEXT = "plaintext"
    KEY_VALUE = "key_value"

    class Configuration
      attr_accessor :region, :client, :client_options
      attr_accessor :cache_ttl, :instrumenter
      attr_accessor :batch, :overwrite, :on_conflict, :prefix
      attr_reader :secrets
      alias_method :aws_region, :region
      alias_method :aws_region=, :region=

      def initialize
        @client_options = {}
        @secrets = []
        @overwrite = false
        @batch = false
        @cache_ttl = 0
        @on_conflict = :raise
        @prefix = ""
      end

      def secret(name, type: :plaintext, **options)
        @secrets << options.merge(name: name, type: type)
      end

      def validate!
        unless cache_ttl.is_a?(Numeric) && cache_ttl.finite? && cache_ttl >= 0 && [true, false].include?(batch) &&
            (instrumenter.nil? || instrumenter.respond_to?(:call))
          raise ConfigurationError, "Invalid read options"
        end

        unless [true, false].include?(overwrite) && [:raise, :skip].include?(on_conflict) &&
            prefix.is_a?(String) && client_options.is_a?(Hash)
          raise ConfigurationError, "Invalid environment or SDK configuration"
        end
      end
    end

    def config
      @config ||= Configuration.new
    end

    def configure
      LOCK.synchronize do
        yield config
        @owned = {}
        @cache = Cache.new
        clear_clients
      end
    end

    def reset!
      stop_refresh!
      LOCK.synchronize do
        @config = Configuration.new
        @owned = {}
        @cache = Cache.new
        clear_clients
      end
    end
  end
end
