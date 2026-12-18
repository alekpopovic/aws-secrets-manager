# frozen_string_literal: true

module AwsSecretsManager
  module Config
    PLAINTEXT = "plaintext"
    KEY_VALUE = "key_value"

    class Configuration
      attr_accessor :region, :client, :client_options
      alias_method :aws_region, :region
      alias_method :aws_region=, :region=

      def initialize
        @client_options = {}
      end
    end

    def config
      @config ||= Configuration.new
    end

    def configure
      LOCK.synchronize do
        yield config
        clear_clients
      end
    end

    def reset!
      LOCK.synchronize do
        @config = Configuration.new
        clear_clients
      end
    end
  end
end
