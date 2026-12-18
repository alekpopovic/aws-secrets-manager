# frozen_string_literal: true

module AwsSecretsManager
  # Bind field reads to a logical identifier without retaining secret values.
  class Secret
    include Redacted

    def initialize(manager, name, options)
      @manager = manager
      @name = name
      @options = options
    end

    # Read one field with optional conversion.
    def fetch(key, **options)
      dig(key, **options)
    end

    # Read a nested field through the manager cache.
    def dig(*path, **options)
      @manager.dig(@name, *path, **@options.merge(options))
    end
  end

  # Per-item result. Diagnostics expose only exception classes.
  class ReadResult < Struct.new(:value, :error, keyword_init: true)
    include Redacted

    # True for successful and optional missing reads.
    def success?
      error.nil?
    end
  end

  # Explicit read operations without environment changes.
  module ReadAPI
    # @type instance: AwsSecretsManager::Manager

    # Bind JSON field lookups to a secret.
    def secret(name, **options)
      Secret.new(self, name, options)
    end

    # Require a successful read even when the supplied options specify optional.
    def fetch!(name, **options)
      fetch(name, **options, optional: false) || raise(SecretNotFoundError, "Missing required secret")
    end

    # Return an ordered result for every item, preserving duplicate names and failures.
    def fetch_many(items)
      raise ValidationError, "Expected an array" unless items.is_a?(Array)

      items.map do |item|
        definition = item.is_a?(String) ? { name: item, type: :plaintext } : item
        ReadResult.new(value: read_many(Validator.call([definition])).first&.last)
      rescue Error => error
        ReadResult.new(error: error.class)
      end
    end

    # Return metadata for fresh cache entries without values.
    def cache_info(name)
      @lock.synchronize { active_cache.info(config.identifier(name)) }
    end

    # Test for a fresh entry, including cached optional misses.
    def cached?(name)
      !cache_info(name).empty?
    end

    # Warm configured reads without exporting their contents.
    def preload!(force: false)
      settings = snapshot
      read_many(Validator.call(settings.secrets), settings, force: force).compact.size
    end

    # Bypass all cached versions of one name, then return the requested value.
    def refresh!(name, **options)
      invalidate!(name)
      fetch(name, **options)
    end
  end
end
