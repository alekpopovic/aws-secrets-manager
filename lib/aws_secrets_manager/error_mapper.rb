# frozen_string_literal: true

module AwsSecretsManager
  # Shared classification for service, batch and metadata failures.
  module ErrorMapper
    # Maps AWS service codes to public exception classes.
    ERRORS = {
      "Throttling" => TransientError,
      "ServiceUnavailableException" => TransientError,
      "LimitExceededException" => TransientError,
      "ExpiredTokenException" => CredentialsError,
      "UnrecognizedClientException" => CredentialsError,
      "InvalidParameterException" => InvalidRequestError,
      "InvalidRequestException" => InvalidRequestError,
      "ThrottlingException" => TransientError,
      "InternalServiceError" => TransientError,
      "ResourceNotFoundException" => SecretNotFoundError,
      "AccessDeniedException" => AccessDeniedError,
      "AccessDenied" => AccessDeniedError,
      "DecryptionFailure" => DecryptionError,
    }.freeze
  end
end
