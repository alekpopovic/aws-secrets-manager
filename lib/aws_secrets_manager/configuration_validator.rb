# frozen_string_literal: true

module AwsSecretsManager
  # Validate manager options without constructing a client or contacting AWS.
  module ConfigurationValidator
    # @type instance: AwsSecretsManager::Config::Configuration

    # Reject incompatible options before committing configuration.
    def validate!
      unless [max_secret_size, max_json_depth, max_env_keys].all? { |limit| limit.is_a?(Integer) && limit.positive? } && max_json_depth <= 100
        raise ConfigurationError, "Invalid input limits"
      end
      unless [reuse_workers, coalesce, env_enabled, strict, require_prefix, require_allowlist].all? { |flag| [true, false].include?(flag) }
        raise ConfigurationError, "Invalid ENV policy"
      end
      raise ConfigurationError, "Invalid secret prefix" unless secret_prefix.is_a?(String)
      raise ConfigurationError, "Invalid negative TTL" unless Validator.duration?(negative_cache_ttl)
      unless Validator.duration?(ttl_jitter) && ttl_jitter <= 0.5 && random.respond_to?(:call) && clock.respond_to?(:call)
        raise ConfigurationError, "Invalid cache timing"
      end
      raise ConfigurationError, "Invalid stale window" unless Validator.duration?(stale_if_error)
      raise ConfigurationError, "Invalid cache wait timeout" unless Validator.duration?(cache_wait_timeout)
      unless (region.nil? || Validator.region?(region)) && (client.nil? || client.respond_to?(:get_secret_value)) &&
          client_options.is_a?(Hash) && client_options.keys.all?(Symbol) &&
          (!client_options.key?(:region) || Validator.region?(client_options[:region])) &&
          (instrumentation_error.nil? || instrumentation_error.respond_to?(:call))
        raise ConfigurationError, "Invalid AWS settings or telemetry callback"
      end

      unless regional_credentials.is_a?(Hash) && regional_credentials.all? { |key, provider| Validator.region?(key) && provider.respond_to?(:credentials) }
        raise ConfigurationError, "Invalid regional credentials"
      end
      unless failover_regions.is_a?(Hash) &&
          failover_regions.all? { |key, target| Validator.region?(key) && Validator.region?(target) && key != target } &&
          circuit_threshold.is_a?(Integer) && circuit_threshold >= 0 && Validator.duration?(circuit_cooldown) &&
          (operation_timeout.nil? || (Validator.duration?(operation_timeout) && operation_timeout.positive?))
        raise ConfigurationError, "Invalid regional read policy"
      end
      known = Aws::SecretsManager::Client.plugins.flat_map { |plugin| plugin.options.map(&:name) }
      raise ConfigurationError, "Unknown AWS client option" unless (client_options.keys - known).empty?

      unless concurrency.is_a?(Integer) && concurrency.between?(1, 32)
        raise ConfigurationError, "Expected concurrency between 1 and 32"
      end

      unless shared_cache.nil? || (shared_cache.is_a?(SharedCache) && region && !coalesce &&
          !cache_max_bytes && negative_cache_ttl.zero? && stale_if_error.zero?)
        raise ConfigurationError, "Shared cache requires an explicit region and compatible cache options"
      end

      if cache_max_bytes && !(cache_max_bytes.is_a?(Integer) && cache_max_bytes.positive?)
        raise ConfigurationError, "Invalid byte budget"
      end
      raise ConfigurationError, "Invalid cache size" unless cache_size.is_a?(Integer) && cache_size.positive?
      raise ConfigurationError, "Unknown missing key policy" unless [:keep, :remove, :raise].include?(on_missing)

      unless protected_keys.is_a?(Array) && protected_keys.all? { |key| Validator.string?(key) }
        raise ConfigurationError, "Invalid protected keys"
      end

      unless Validator.duration?(cache_ttl) && [true, false].include?(batch) &&
          (instrumenter.nil? || instrumenter.respond_to?(:call))
        raise ConfigurationError, "Invalid read options"
      end

      unless [true, false].include?(overwrite) && [:raise, :skip].include?(on_conflict) &&
          prefix.is_a?(String) && client_options.is_a?(Hash)
        raise ConfigurationError, "Invalid environment or SDK configuration"
      end
    end
  end
end
