# frozen_string_literal: true

module AwsSecretsManager
  # Guard a staged load against superseding reads and configuration changes.
  module LoadTransaction
    # @type instance: AwsSecretsManager::Manager

    private

    # Only remove fields previously exported by the same configured projection.
    def apply(definitions, settings, overwrite:, configured: false)
      raise ConfigurationError, "ENV exports disabled" unless settings.env_enabled

      validate_exports!(definitions, settings)
      scope = settings.immutable(definitions.map { |item| [item.fetch(:region, settings.region), settings.identifier(item[:name])] })
      token = Object.new
      @lock.synchronize do
        check_revision!(settings)
        @loads ||= Hash.new
        scope.each { |source| @loads[source] = token }
      end
      writer, projections, loaded = stage(definitions, settings, configured)
      # @type var notifications: Array[[untyped, String]]
      notifications = Array.new
      changed = @lock.synchronize do
        check_revision!(settings)
        raise StaleLoadError, "Load superseded" unless scope.all? { |source| @loads[source] == token }

        @owned ||= Hash.new
        changes = writer.write(overwrite: overwrite, on_conflict: settings.on_conflict, owned: @owned,
          missing: configured ? settings.on_missing : :keep, scope: projections)
        changes.each do |key, value|
          source = value.nil? ? @owned.fetch(key).first : writer.sources.fetch(key)
          index = projections.index(source.last)
          hook = definitions[index][:on_change] if index
          notifications << [hook, key] if hook
          if value.nil?
            @owned.delete(key)
          else
            @owned[key] = [writer.sources.fetch(key), value]
          end
        end
        @loaded = [settings.revision, loaded, writer.skipped_conflicts] if configured
        changes.keys
      end
      notifications.group_by(&:first).each do |callback, pairs|
        callback.call(pairs.map(&:last))
      rescue StandardError
        Instrumentation.emit(settings, :callback_error, success: false)
      end
      changed
    rescue EnvConflictError
      Instrumentation.emit(settings, :conflict, success: false)
      raise
    ensure
      @lock.synchronize { @loads&.delete_if { |_, current| current == token } }
    end
  end
end
