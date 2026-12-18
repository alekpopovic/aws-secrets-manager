# frozen_string_literal: true

module AwsSecretsManager
  # Declarative JSON field defaults, conversions and validation.
  class Schema
    include Redacted
    include Casting

    attr_reader :config

    def initialize(config)
      @config = config
      @fields = {}
    end

    %i[string integer float boolean array json].each do |type|
      define_method(type) do |key, **options|
        # @type self: AwsSecretsManager::Schema
        field(key, cast: type, **options)
      end
    end

    # Register one field. Callable casts and predicates must be supplied in Ruby.
    def field(key, cast: nil, required: false, default: Metadata::UNSET, validate: nil)
      unless Validator.string?(key.to_s) && !@fields.key?(key.to_s) && [true, false].include?(required) &&
          (validate.nil? || validate.respond_to?(:call))
        raise ValidationError, "Invalid schema field"
      end
      @fields[key.to_s] = [cast, required, default, validate]
    end

    # Freeze field definitions before sharing the schema.
    def seal
      @fields = config.immutable(@fields)
      @config = config.dup.freeze
      freeze
    end

    # Apply declared constraints while preserving undeclared fields.
    def apply(object)
      output = object.to_h.dup
      @fields.each do |key, (cast, required, default, predicate)|
        value = object.fetch(key, default)
        if value.equal?(Metadata::UNSET)
          raise InvalidSecretFormatError, "Missing required field" if required

          next
        end
        output[key] = convert(value, cast)
        raise InvalidSecretFormatError, "Invalid field" if predicate && !predicate.call(output[key])
      end
      output
    rescue StandardError
      raise InvalidSecretFormatError, "JSON schema validation failed", cause: nil
    end
  end
end
