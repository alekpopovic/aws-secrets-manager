# frozen_string_literal: true

module AwsSecretsManager
  # Commits staged values after checking the current configuration revision.
  module Loader
    # Fetch and evaluate configured exports without updating ENV or ownership.
    def plan
      settings = snapshot
      definitions = Validator.call(settings.secrets)
      validate_exports!(definitions, settings)
      writer, projections = stage(definitions, settings, true)
      @lock.synchronize do
        check_revision!(settings)
        writer.plan(overwrite: settings.overwrite, on_conflict: settings.on_conflict,
          owned: @owned || {}, missing: settings.on_missing, scope: projections)
      end
    end

    private

    def validate_exports!(definitions, settings)
      preview = EnvWriter.new(settings.protected_keys, max_keys: settings.max_env_keys)
      definitions.each do |item|
        settings.identifier(item[:name])
        if (settings.strict || settings.require_prefix) && item.fetch(:prefix, settings.prefix).strip.empty?
          raise ValidationError, "An ENV prefix is required"
        end
        if (settings.strict || settings.require_allowlist) && item[:type] == "key_value" && item.fetch(:only, []).empty?
          raise ValidationError, "An explicit field allowlist is required"
        end
        sample = if item[:type] == "key_value"
          item.fetch(:only, []).to_h { |key| [key, ""] }
        else
          ""
        end
        preview.add(item[:name], sample, { prefix: settings.prefix }.merge(item))
      end
    end

    # Only remove fields previously exported by the same configured projection.
    def apply(definitions, settings, overwrite:, configured: false)
      raise ConfigurationError, "ENV exports disabled" unless settings.env_enabled

      validate_exports!(definitions, settings)
      scope = settings.immutable(definitions.map { |item| [item.fetch(:region, settings.region), settings.identifier(item[:name])] })
      token = Object.new
      @lock.synchronize do
        check_revision!(settings)
        @loads ||= {}
        scope.each { |source| @loads[source] = token }
      end
      writer, projections, loaded = stage(definitions, settings, configured)
      @lock.synchronize do
        check_revision!(settings)
        raise StaleLoadError, "Load superseded" unless scope.all? { |source| @loads[source] == token }

        @owned ||= {}
        changes = writer.write(overwrite: overwrite, on_conflict: settings.on_conflict, owned: @owned,
          missing: configured ? settings.on_missing : :keep, scope: projections)
        changes.each do |key, value|
          if value.nil?
            @owned.delete(key)
          else
            @owned[key] = [writer.sources.fetch(key), value]
          end
        end
        @loaded = [settings.revision, loaded, writer.skipped_conflicts] if configured
        changes.keys
      end
    rescue EnvConflictError
      Instrumentation.emit(settings, :conflict, success: false)
      raise
    ensure
      @lock.synchronize { @loads&.delete_if { |_, current| current == token } }
    end

    def stage(definitions, settings, configured)
      projections = definitions.map do |item|
        settings.immutable({ region: settings.region, prefix: settings.prefix }.merge(item).merge(name: settings.identifier(item[:name]))
          .slice(:region, :name, :type, :prefix, :mapping, :as, :only, :flatten, :version_id, :version_stage))
      end
      writer = EnvWriter.new(settings.protected_keys, max_keys: settings.max_env_keys)
      results = read_many(definitions, settings)
      definitions.zip(results, projections).each do |definition, result, projection|
        next unless result

        name = settings.secret_prefix.empty? || definition[:name].start_with?("arn:") ? result.first : definition[:name]
        writer.add(name, result.last, projection.merge(configured: configured))
      end
      [writer, projections, results.compact.size]
    end
  end
end
