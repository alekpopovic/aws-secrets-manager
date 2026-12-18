# frozen_string_literal: true

module AwsSecretsManager
  # Reads selected JSON fields or AWS metadata.
  module Metadata
    include Casting
    # Sentinel marking the absence of a fallback.
    UNSET = Object.new.freeze

    # Read a JSON field and preserve its JSON type.
    def fetch_key(name, key, cast: nil, **options)
      dig(name, key, cast: cast, **options)
    end

    # Follow string keys and integer array indices into a JSON secret.
    def dig(name, *path, cast: nil, default: UNSET, **options)
      raise ValidationError, "Expected a field path" if path.empty?

      object = fetch(name, **options, type: :key_value)
      return default.equal?(UNSET) ? nil : default if object.nil?

      value = path.reduce(object) do |current, key|
        case current
        when Hash then current.fetch(key.to_s)
        when Array then current.fetch(key)
        else raise InvalidSecretFormatError, "Cannot traverse scalar"
        end
      rescue IndexError
        return default unless default.equal?(UNSET)

        raise SecretNotFoundError, "Missing JSON field", cause: nil
      rescue TypeError
        raise ValidationError, "Expected an integer array index", cause: nil
      end
      convert(value, cast)
    end

    # Request AWS metadata without reading the secret value.
    def describe(name, region: config.region)
      settings = snapshot
      Validator.call([{ name: name, type: :plaintext, region: region }.compact])
      connection(region, settings).describe_secret(secret_id: settings.identifier(name)).to_h
    rescue Aws::SecretsManager::Errors::ServiceError => error
      raise Fetcher::ERRORS.fetch(error.code, FetchError), "AWS metadata request failed", cause: nil
    rescue Seahorse::Client::NetworkingError
      raise FetchError, "AWS network request failed", cause: nil
    end

    # Check presence with DescribeSecret. Permission failures propagate.
    def exists?(name, **options)
      describe(name, **options)
      true
    rescue SecretNotFoundError
      false
    end
  end
end
