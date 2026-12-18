# frozen_string_literal: true

module AwsSecretsManager
  # Validates and normalizes secret definitions before AWS access.
  module Validator
    # Accepted secret definition keys.
    FIELDS = %w[name type version_id version_stage optional region as prefix mapping only flatten].freeze

    module_function

    # Convert supported keys to symbols and validate each option.
    def call(input)
      unless input.is_a?(Array) && !input.empty?
        raise ValidationError, "Expected a non-empty array of secrets"
      end

      input.map do |entry|
        raise ValidationError, "Expected a secret definition" unless entry.is_a?(Hash)

        secret = entry.transform_keys(&:to_s)
        invalid! unless (secret.keys - FIELDS).empty? && secret.length == entry.length
        invalid! unless string?(secret["name"])
        secret["type"] = secret["type"].to_s
        invalid! unless %w[plaintext key_value binary].include?(secret["type"])
        secret.slice("as", "region", "version_id", "version_stage").each_value { |value| invalid! unless string?(value) }
        secret.slice("optional", "flatten").each_value { |value| invalid! unless [true, false].include?(value) }
        invalid! unless secret.fetch("prefix", "").is_a?(String)
        only = secret.fetch("only", [])
        mapping = secret.fetch("mapping", {})
        invalid! unless only.is_a?(Array) && only.all? { |key| string?(key) }
        invalid! unless mapping.is_a?(Hash) && mapping.all? { |key, value| string?(key) && string?(value) }
        if secret["type"] == "key_value"
          invalid! if secret.key?("as")
        else
          invalid! if !(secret.keys & %w[only mapping flatten]).empty?
        end
        secret.transform_keys(&:to_sym)
      end
    end

    def string?(value)
      value.is_a?(String) && !value.strip.empty?
    end

    def invalid!
      raise ValidationError, "Invalid secret definition"
    end
  end
end
