# frozen_string_literal: true

module AwsSecretsManager
  # Reuses clients with matching SDK configuration.
  class ClientFactory
    include Redacted

    def initialize
      @clients = {}
    end

    # Select an injected client or build a regional SDK client.
    def build(settings, region)
      return settings.client if settings.client && region == settings.region

      options = settings.client_options.dup
      options[:region] = region if region
      if settings.regional_credentials.key?(region)
        options[:credentials] = settings.regional_credentials.fetch(region)
      end
      @clients[options] ||= Aws::SecretsManager::Client.new(**options)
    end
  end
end
