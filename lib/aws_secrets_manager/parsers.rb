# frozen_string_literal: true

module AwsSecretsManager
  # Validates text encoding and JSON structure while preserving binary bytes.
  module Parsers
    private

    def parse(response, type)
      value = type == "binary" ? response.secret_binary : response.secret_string
      raise InvalidSecretFormatError, "Missing or empty secret" if value.nil? || value.empty?
      raise InvalidSecretFormatError, "Secret exceeds byte limit" if value.bytesize > @settings.max_secret_size
      return value if type == "binary"

      value = value.dup.force_encoding(Encoding::UTF_8)
      raise InvalidSecretFormatError, "Invalid UTF-8" unless value.valid_encoding?
      return value if type == "plaintext"

      object = StrictJSON.parse(value, max_nesting: @settings.max_json_depth)
      unless object.is_a?(Hash) && !object.empty?
        raise InvalidSecretFormatError, "Expected a non-empty JSON object"
      end
      object
    rescue JSON::ParserError
      raise InvalidSecretFormatError, "Invalid secret JSON", cause: nil
    end
  end
end
