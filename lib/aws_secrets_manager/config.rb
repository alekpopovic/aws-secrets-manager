# frozen_string_literal: true

module AwsSecretsManager
  module Config
    PLAINTEXT = "plaintext"
    KEY_VALUE = "key_value"

    class Configuration
      attr_accessor :region, :client, :client_options
      attr_accessor :batch, :overwrite, :on_conflict, :prefix
      attr_reader :secrets
      alias_method :aws_region, :region
      alias_method :aws_region=, :region=

      def initialize
        @client_options = {}
        @secrets = []
        @overwrite = false
        @batch = false
        @on_conflict = :raise
        @prefix = ""
      end

      def secret(name, type: :plaintext, **options)
        @secrets << options.merge(name: name, type: type)
      end

      def validate!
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
        clear_clients
      end
    end

    def reset!
      LOCK.synchronize do
        @config = Configuration.new
        @owned = {}
        clear_clients
      end
    end
  end
end
