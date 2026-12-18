# frozen_string_literal: true

module AwsSecretsManager
  # Validates and normalizes secret definitions before AWS access.
  module Validator
    # Accepted secret definition keys.
    FIELDS = %w[on_change schema cache_ttl name type version_id version_stage optional region as prefix mapping only flatten].freeze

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
        validate_identity!(secret)
        invalid! unless duration?(secret.fetch("cache_ttl", 0))
        secret["type"] = secret["type"].to_s
        invalid! unless %w[plaintext key_value binary].include?(secret["type"])
        secret.slice("as", "region", "version_id", "version_stage").each_value { |value| invalid! unless string?(value) }
        secret.slice("optional", "flatten").each_value { |value| invalid! unless [true, false].include?(value) }
        invalid! unless secret.fetch("prefix", "").is_a?(String)
        only = secret.fetch("only", [])
        # @type var empty_mapping: Hash[String, String]
        empty_mapping = {}
        mapping = secret.fetch("mapping", empty_mapping)
        invalid! unless only.is_a?(Array) && only.all? { |key| string?(key) }
        invalid! unless mapping.is_a?(Hash) && mapping.all? { |key, value| string?(key) && string?(value) }
        invalid! if secret.key?("on_change") && !secret["on_change"].respond_to?(:call)
        if secret.key?("schema")
          invalid! unless secret["type"] == "key_value" && secret["schema"].is_a?(Schema) && secret["schema"].frozen?
        end
        if secret["type"] == "key_value"
          invalid! if secret.key?("as")
        else
          invalid! if !(secret.keys & %w[only mapping flatten]).empty?
        end
        secret.transform_keys(&:to_sym)
      end
    end

    def validate_identity!(secret)
      id = secret["name"]
      invalid! unless string?(id) && id.length <= 2048
      if id.start_with?("arn:")
        invalid! unless id.match?(%r{\Aarn:aws[a-z0-9-]*:secretsmanager:[a-z0-9-]+:\d{12}:secret:[\w/+=.@-]+\z})
      else
        invalid! unless id.match?(%r{\A[\w/+=.@-]+\z})
      end
      invalid! if secret.key?("region") && !region?(secret["region"])
      invalid! if secret.key?("version_id") && !secret["version_id"].to_s.length.between?(32, 64)
      invalid! if secret["version_stage"].to_s.length > 256
    end

    def region?(region)
      region.is_a?(String) && region.match?(/\A[a-z]{2}(?:-[a-z0-9]+)+-\d+\z/)
    end

    def duration?(value)
      value.is_a?(Numeric) && value.real? && value.finite? && value >= 0
    end

    def string?(value)
      value.is_a?(String) && !value.strip.empty?
    end

    def invalid!
      raise ValidationError, "Invalid secret definition"
    end
  end
end
