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

      def load_yaml(path, environment: nil)
        require "yaml"

        data = YAML.safe_load(File.read(path), aliases: false)
        data = data.fetch(environment.to_s) if environment && data.is_a?(Hash)
        unless data.is_a?(Hash) && (data.keys - %w[region prefix secrets]).empty?
          raise ConfigurationError, "Expected region, prefix and secrets"
        end

        definitions = Validator.call(data.fetch("secrets"))
        selected_region = data.fetch("region", region)
        selected_prefix = data.fetch("prefix", prefix)
        unless (selected_region.nil? || Validator.string?(selected_region)) && selected_prefix.is_a?(String)
          raise ConfigurationError, "Invalid YAML options"
        end
        @region = selected_region
        @prefix = selected_prefix
        @secrets = definitions
      rescue Psych::Exception, KeyError, SystemCallError
        raise ConfigurationError, "Cannot load YAML configuration", cause: nil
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
        @load_token = nil
        @owned = {}
        @cache = Cache.new
        clear_clients
      end
    end

    def reset!
      stop_refresh!
      LOCK.synchronize do
        @config = Configuration.new
        @load_token = nil
        @owned = {}
        @cache = Cache.new
        clear_clients
      end
    end
  end
end
