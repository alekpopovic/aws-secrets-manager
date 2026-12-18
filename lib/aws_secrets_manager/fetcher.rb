# frozen_string_literal: true

module AwsSecretsManager
  # Converts SDK responses into name and parsed value pairs.
  class Fetcher
    include Redacted
    include Parsers

    # Maps AWS service codes to public exception classes.
    ERRORS = {
      "ThrottlingException" => TransientError,
      "InternalServiceError" => TransientError,
      "ResourceNotFoundException" => SecretNotFoundError,
      "AccessDeniedException" => AccessDeniedError,
      "AccessDenied" => AccessDeniedError,
      "DecryptionFailure" => DecryptionError,
    }.freeze

    def initialize(client, settings = Config::Configuration.new)
      @settings = settings
      @client = client
    end

    # Fetch one version and sanitize SDK errors.
    def fetch(secret)
      options = secret.slice(:version_id, :version_stage)
      response = @client.get_secret_value(secret_id: secret[:name], **options)
      report_retries(response)
      [response.name || secret[:name], parse(response, secret[:type])]
    rescue Aws::SecretsManager::Errors::ServiceError => error
      return if secret[:optional] && error.code == "ResourceNotFoundException"

      raise ERRORS.fetch(error.code, FetchError), "AWS secret request failed", cause: nil
    rescue Seahorse::Client::NetworkingError
      raise TransientError, "AWS network request failed", cause: nil
    end

    # Match unordered AWS batch responses by name or full ARN.
    def batch(secrets)
      result = @client.batch_get_secret_value(secret_id_list: secrets.map { |item| item[:name] })
      report_retries(result)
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
    rescue Aws::SecretsManager::Errors::ServiceError => error
      raise ERRORS.fetch(error.code, FetchError), "AWS batch request failed", cause: nil
    rescue Seahorse::Client::NetworkingError
      raise TransientError, "AWS network request failed", cause: nil
    end

    private

    def report_retries(response)
      return unless response.respond_to?(:context)

      attempts = response.context.retries
      Instrumentation.emit(@settings, :retry, count: attempts) if attempts.positive?
    end
  end
end
