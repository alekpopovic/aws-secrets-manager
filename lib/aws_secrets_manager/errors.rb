# frozen_string_literal: true

module AwsSecretsManager
  class Error < StandardError; end
  class ConfigurationError < Error; end
  class ValidationError < Error; end
  class SecretNotFoundError < Error; end
  class InvalidSecretFormatError < Error; end
  class AccessDeniedError < Error; end
  class DecryptionError < Error; end
  class EnvConflictError < Error; end
  class FetchError < Error; end
  class StaleLoadError < Error; end

  module Errors
    Error = AwsSecretsManager::Error
  end
end
