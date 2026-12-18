# frozen_string_literal: true

module AwsSecretsManager
  module Client
    def client(region = config.region)
      LOCK.synchronize do
        return config.client if config.client && region == config.region

        options = config.client_options.dup
        options[:region] = region if region
        @clients ||= {}
        @clients[options] ||= Aws::SecretsManager::Client.new(**options)
      end
    end

    private

    def clear_clients
      @clients = {}
    end
  end
end
