# frozen_string_literal: true

module AwsSecretsManager
  # Provides per-manager access to regional SDK clients.
  module Client
    # @type instance: AwsSecretsManager::Manager

    # Return the cached AWS SDK client for a region.
    def client(region = config.region)
      @lock.synchronize do
        @factory ||= ClientFactory.new
        @factory.build(config, region)
      end
    end

    private

    def clear_clients
      @factory = nil
    end
  end
end
