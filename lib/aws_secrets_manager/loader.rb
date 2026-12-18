# frozen_string_literal: true

module AwsSecretsManager
  # Commits staged values after checking the current configuration revision.
  module Loader
    private

    def validate_exports!(definitions, settings)
      definitions.each do |item|
        if (settings.strict || settings.require_prefix) && item.fetch(:prefix, settings.prefix).strip.empty?
          raise ValidationError, "An ENV prefix is required"
        end
        if (settings.strict || settings.require_allowlist) && item[:type] == "key_value" && item.fetch(:only, []).empty?
          raise ValidationError, "An explicit field allowlist is required"
        end
      end
    end

    # Only remove fields previously exported by the same configured projection.
    def apply(definitions, settings, overwrite:, configured: false)
      validate_exports!(definitions, settings)
      scope = settings.immutable(definitions.map { |item| [item.fetch(:region, settings.region), settings.identifier(item[:name])] })
      projections = definitions.map do |item|
        settings.immutable({ region: settings.region, prefix: settings.prefix }.merge(item).merge(name: settings.identifier(item[:name]))
          .slice(:region, :name, :type, :prefix, :mapping, :as, :only, :flatten, :version_id, :version_stage))
      end
      token = Object.new
      @lock.synchronize do
        check_revision!(settings)
        @loads ||= {}
        scope.each { |source| @loads[source] = token }
      end
      writer = EnvWriter.new(settings.protected_keys, max_keys: settings.max_env_keys)
      definitions.zip(read_many(definitions, settings), projections).each do |_, result, projection|
        writer.add(*result, projection.merge(configured: configured)) if result
      end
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
        changes.keys
      end
    ensure
      @lock.synchronize { @loads&.delete_if { |_, current| current == token } }
    end
  end
end
