# frozen_string_literal: true

module AwsSecretsManager
  # Common exception for manager failures.
  class Error < StandardError; end
  # Invalid manager, worker or YAML configuration.
  class ConfigurationError < Error; end
  # Invalid secret definition or incompatible options.
  class ValidationError < Error; end
  # A required secret or field is missing.
  class SecretNotFoundError < Error; end
  # A response cannot be parsed or exported safely.
  class InvalidSecretFormatError < Error; end
  # The caller lacks permission for an AWS operation.
  class AccessDeniedError < Error; end
  # The service could not decrypt a secret.
  class DecryptionError < Error; end
  # Multiple sources target a key or a protected value would change.
  class EnvConflictError < Error; end
  # An AWS service or transport request failed.
  class FetchError < Error; end
  # Rejected or expired credentials.
  class CredentialsError < FetchError; end
  # AWS could not process the requested operation.
  class InvalidRequestError < FetchError; end
  # Retryable transport or service failure.
  class TransientError < FetchError; end
  # A newer load or a configuration change superseded this response.
  class StaleLoadError < Error; end

  # Compatibility namespace for legacy exception handling.
  module Errors
    # Alias for applications rescuing the original error constant.
    Error = AwsSecretsManager::Error
  end
end
