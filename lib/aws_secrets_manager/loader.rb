# frozen_string_literal: true

module AwsSecretsManager
  # Commits staged values after checking the current configuration revision.
  module Loader
    private

    # Apply Rails options before application initializers.
    def apply(definitions, settings, overwrite:, configured: false)
      scope = settings.immutable(definitions.map { |item| [item.fetch(:region, settings.region), item[:name]] })
      token = Object.new
      LOCK.synchronize do
        check_revision!(settings)
        @loads ||= {}
        scope.each { |source| @loads[source] = token }
      end
      writer = EnvWriter.new(settings.protected_keys)
      definitions.zip(read_many(definitions, settings)).each do |secret, result|
        writer.add(*result, { prefix: settings.prefix, region: settings.region }.merge(secret)) if result
      end
      LOCK.synchronize do
        check_revision!(settings)
        raise StaleLoadError, "Load superseded" unless scope.all? { |source| @loads[source] == token }

        @owned ||= {}
        changes = writer.write(overwrite: overwrite, on_conflict: settings.on_conflict, owned: @owned,
          missing: configured ? settings.on_missing : :keep, scope: scope)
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
      LOCK.synchronize { @loads&.delete_if { |_, current| current == token } }
    end
  end
end
