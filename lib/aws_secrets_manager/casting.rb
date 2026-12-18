# frozen_string_literal: true

module AwsSecretsManager
  # Explicit conversion of JSON fields, with input-free diagnostics.
  module Casting
    private

    def custom_cast(callable, value)
      callable.call(value)
    rescue StandardError
      raise InvalidSecretFormatError, "Custom conversion failed", cause: nil
    end

    def convert(value, type)
      return custom_cast(type, value) if type.respond_to?(:call)

      case type
      when nil then value
      when :integer
        raise ArgumentError unless value.is_a?(Integer) || value.is_a?(String)

        Integer(value.to_s, 10)
      when :float
        number = Float(value)
        raise ArgumentError unless number.finite?

        number
      when :string
        raise ArgumentError if value.nil? || value.is_a?(Array) || value.is_a?(Hash)

        value.to_s
      when :boolean
        raise ArgumentError unless [true, false, "true", "false"].include?(value)

        value.to_s == "true"
      when :json, :array
        parsed = value.is_a?(String) ? StrictJSON.parse(value, max_nesting: config.max_json_depth) : value
        raise ArgumentError if type == :array && !parsed.is_a?(Array)

        parsed
      else
        raise ValidationError, "Unsupported cast"
      end
    rescue TypeError, ArgumentError, JSON::ParserError
      raise InvalidSecretFormatError, "Cannot convert JSON field", cause: nil
    end
  end
end
