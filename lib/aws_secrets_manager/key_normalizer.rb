# frozen_string_literal: true

module AwsSecretsManager
  # Transform logical names to portable environment identifiers.
  module KeyNormalizer
    private

    def normalize(key)
      key = key.gsub(/([A-Z])([A-Z][a-z])/, '\1_\2').gsub(/([a-z\d])([A-Z])/, '\1_\2')
      key = key.gsub(/[^a-zA-Z0-9_]+/, "_").upcase
      raise InvalidSecretFormatError, "Invalid environment key" unless key.match?(/\A[A-Z_][A-Z_0-9]*\z/)

      key
    end
  end
end
