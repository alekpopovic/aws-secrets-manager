# frozen_string_literal: true

module AwsSecretsManager
  # Reads selected JSON fields or AWS metadata.
  module Metadata
    include Casting

    # Read a JSON field and preserve its JSON type.
    def fetch_key(name, key, cast: nil, **options)
      object = fetch(name, type: :key_value, **options)
      return if object.nil?

      convert(object.fetch(key.to_s) { raise SecretNotFoundError, "Missing JSON field" }, cast)
    end

    # Request AWS metadata without reading the secret value.
    def describe(name, region: config.region)
      settings = snapshot
      Validator.call([{ name: name, type: :plaintext, region: region }.compact])
      connection(region, settings).describe_secret(secret_id: name).to_h
    rescue Aws::SecretsManager::Errors::ServiceError => error
      raise Fetcher::ERRORS.fetch(error.code, FetchError), "AWS metadata request failed", cause: nil
    rescue Seahorse::Client::NetworkingError
      raise FetchError, "AWS network request failed", cause: nil
    end

    # Check presence with DescribeSecret. Permission failures propagate.
    def exists?(name, **options)
      describe(name, **options)
      true
    rescue SecretNotFoundError
      false
    end
  end
end
