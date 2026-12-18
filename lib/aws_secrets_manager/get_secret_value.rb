# frozen_string_literal: true

module AwsSecretsManager
  # Public secret read, export and cache management operations.
  module GetSecretValue
    # @type instance: AwsSecretsManager::Manager
    include SecretReader
    include Loader
    include Metadata
    include ReadAPI

    # Read one secret without modifying ENV. Returns nil for an optional missing secret.
    def fetch(name, type: :plaintext, **options)
      definition = Validator.call([options.merge(name: name, type: type)]).first
      read_many([definition]).first&.last
    end

    # Return values indexed by unique secret names, preserving input order.
    def fetch_all(secrets = nil)
      settings = snapshot
      definitions = Validator.call(secrets || settings.secrets)
      names = definitions.map { |secret| secret[:name] }
      raise ValidationError, "Duplicate names in fetch_all" unless names.uniq == names

      names.zip(read_many(definitions, settings).map { |result| result&.last }).to_h
    end

    # Check all configured definitions without contacting AWS.
    def validate!
      settings = snapshot
      validate_exports!(Validator.call(settings.secrets), settings)
      true
    end

    # Validate, stage and apply values. Returns an array of changed ENV names.
    def load!(name = nil, **options)
      raise ValidationError, "Options require a secret name" if name.nil? && !options.empty?

      settings = snapshot
      definitions = name.nil? ? settings.secrets : [{ type: :plaintext }.merge(options).merge(name: name)]
      measure(settings, :load, definitions.size) do
        apply(Validator.call(definitions), settings, overwrite: settings.overwrite, configured: name.nil?)
      end
    end

    # Discard cached reads.
    def clear_cache!
      @lock.synchronize { @cache = Cache.new }
      true
    end

    # Evict cached versions of the specified secret.
    def invalidate!(name)
      @lock.synchronize { @cache&.invalidate(config.identifier(name)) }
      true
    end

    # Return cache and request counts and refresh status without secret data.
    def stats
      @lock.synchronize do
        active_cache.stats.merge(aws_requests: @requests || 0, refresh_running: refresh_running?,
          last_refresh_success: last_refresh_at && last_refresh_error.nil?)
      end
    end

    # Report local loading and polling state. Never contacts AWS.
    def health
      @lock.synchronize do
        configured = config.secrets.size
        loaded, skipped = @loaded && @loaded.first.equal?(config.revision) ? @loaded.drop(1) : [0, 0]
        status = if last_refresh_error || skipped.positive?
          :degraded
        elsif configured.zero? || loaded.zero?
          :unloaded
        else
          :healthy
        end
        stats.merge(status: status, skipped_conflicts: skipped, configured_secrets: configured, loaded_secrets: loaded)
      end
    end

    # Discard cached results and reload configured definitions.
    def reload!
      measure(config, :reload, config.secrets.size) do
        clear_cache!
        load!
      end
    end

    # Legacy loader that allows overwrites except protected names.
    def get_secret_value(input)
      raise ValidationError, "Expected a hash" unless input.is_a?(Hash)

      definitions = Validator.call(input[:secrets] || input["secrets"])
      apply(definitions, snapshot, overwrite: true)
      definitions
    end

    private

    def snapshot
      @lock.synchronize do
        return @snapshot if @snapshot&.revision.equal?(config.revision)

        config.validate!
        unless @ownership_revision.equal?(config.source_revision)
          @owned = Hash.new
          @ownership_revision = config.source_revision
        end
        @snapshot = config.dup.freeze
      end
    end

    def check_revision!(settings)
      raise StaleLoadError, "Configuration changed" unless settings.revision.equal?(config.revision)
    end
  end
end
