# frozen_string_literal: true

module AwsSecretsManager
  module Validator
    module_function

    def call(input)
      unless input.is_a?(Array) && !input.empty?
        raise ValidationError, "Expected a non-empty array of secrets"
      end

      input.map do |entry|
        raise ValidationError, "Expected a secret definition" unless entry.is_a?(Hash)

        secret = entry.transform_keys(&:to_s)
        unless secret["name"].is_a?(String) && !secret["name"].strip.empty?
          raise ValidationError, "Secret name is required"
        end
        type = secret["type"].to_s
        raise ValidationError, "Unsupported secret type" unless %w[plaintext key_value].include?(type)

        { name: secret["name"], type: type }
      end
    end
  end
end
