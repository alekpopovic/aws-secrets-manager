# frozen_string_literal: true

module AwsSecretsManager
  class Fetcher
    include Redacted

    ERRORS = {
      "ResourceNotFoundException" => SecretNotFoundError,
      "AccessDeniedException" => AccessDeniedError,
      "AccessDenied" => AccessDeniedError,
      "DecryptionFailure" => DecryptionError,
    }.freeze

    def initialize(client)
      @client = client
    end

    def fetch(secret)
      options = secret.slice(:version_id, :version_stage)
      response = @client.get_secret_value(secret_id: secret[:name], **options)
      [response.name || secret[:name], parse(response, secret[:type])]
    rescue Aws::SecretsManager::Errors::ServiceError => e
      return if secret[:optional] && e.code == "ResourceNotFoundException"

      raise ERRORS.fetch(e.code, FetchError), "AWS secret request failed", cause: nil
    rescue Seahorse::Client::NetworkingError
      raise FetchError, "AWS network request failed", cause: nil
    end

    def batch(secrets)
      result = @client.batch_get_secret_value(secret_id_list: secrets.map { |item| item[:name] })
      entries = result.secret_values || []
      failures = result.errors || []
      secrets.map do |secret|
        id = secret[:name]
        error = failures.find { |failure| failure.secret_id == id }
        if error
          next if secret[:optional] && error.error_code == "ResourceNotFoundException"

          raise ERRORS.fetch(error.error_code, FetchError), "AWS batch item failed"
        end
        entry = entries.find { |item| item.name == id || item.arn == id }
        raise FetchError, "Incomplete AWS batch response" unless entry

        [entry.name || id, parse(entry, secret[:type])]
      end
    rescue Aws::SecretsManager::Errors::ServiceError => e
      raise ERRORS.fetch(e.code, FetchError), "AWS batch request failed", cause: nil
    rescue Seahorse::Client::NetworkingError
      raise FetchError, "AWS network request failed", cause: nil
    end

    private

    def parse(response, type)
      value = type == "binary" ? response.secret_binary : response.secret_string
      raise InvalidSecretFormatError, "Missing or empty secret" if value.nil? || value.empty?
      return value unless type == "key_value"

      object = JSON.parse(value)
      unless object.is_a?(Hash) && !object.empty?
        raise InvalidSecretFormatError, "Expected a non-empty JSON object"
      end
      object
    rescue JSON::ParserError
      raise InvalidSecretFormatError, "Invalid secret JSON", cause: nil
    end
  end
end
