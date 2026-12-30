# frozen_string_literal: true

module AwsSecretsManager
  # Public secret read, export and cache management operations.
  module GetSecretValue
    # @type instance: AwsSecretsManager::Manager
    include SecretReader
    include Loader
    include Metadata
    include ReadAPI
    include Async

    # Read one secret without modifying ENV. Returns nil for an optional missing secret.
    def fetch(name, type: :plaintext, **options)
      definition = Validator.call([options.merge(name: name, type: type)]).first
      read_many([definition]).first&.last
    end

    # Return values indexed by unique secret names, preserving input order.
    def fetch_all(secrets = nil)
      settings = snapshot
      read_all(Validator.call(secrets || settings.secrets), settings)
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

    # Clear this manager's local entries and its configured shared namespace.
    def clear_cache!
      shared = @lock.synchronize do
        @cache = Cache.new
        config.shared_cache
      end
      shared&.invalidate
      true
    end

    # Evict all variants of the specified secret.
    def invalidate!(name)
      invalidate_many!([name])
    end

    # Validate every logical name before evicting any of them.
    def invalidate_many!(names)
      invalidate_names(names, snapshot)
    end

    # Evict all versions after rotation and return the new checkpoint, or nil.
    def invalidate_if_changed!(name, version_id:, region: config.region)
      settings = snapshot
      current = current_version(name, region: region)
      return if current == version_id

      invalidate_names([name], settings)
      current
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

    def invalidate_names(names, settings)
      raise ValidationError, "Expected secret names" unless names.is_a?(Array) && !names.empty?

      identifiers = names.map do |name|
        Validator.validate_identity!("name" => name)
        settings.identifier(name)
      end.uniq
      @lock.synchronize do
        check_revision!(settings)
        identifiers.each { |identifier| active_cache.invalidate(identifier) }
        @loads&.delete_if { |source, _| identifiers.include?(source.last) }
      end
      identifiers.each { |identifier| settings.shared_cache.invalidate(identifier) } if settings.shared_cache
      Instrumentation.emit(settings, :invalidate, count: identifiers.size)
      true
    end

    def read_all(definitions, settings)
      names = definitions.map { |secret| secret[:name] }
      raise ValidationError, "Duplicate names in fetch_all" unless names.uniq == names

      names.zip(read_many(definitions, settings).map { |result| result&.last }).to_h
    end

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
