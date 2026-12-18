# frozen_string_literal: true

module AwsSecretsManager
  class ClientFactory
    include Redacted

    def initialize
      @clients = {}
    end

    def build(settings, region)
      return settings.client if settings.client && region == settings.region

      options = settings.client_options.dup
      options[:region] = region if region
      @clients[options] ||= Aws::SecretsManager::Client.new(**options)
    end
  end
end
