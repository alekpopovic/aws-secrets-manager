# frozen_string_literal: true

module AwsSecretsManager
  module Client
    def client(region = config.region)
      LOCK.synchronize do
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
