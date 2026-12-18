# frozen_string_literal: true

module AwsSecretsManager
  module Loader
    private

    def apply(definitions, settings, overwrite:, configured: false)
      token = LOCK.synchronize do
        check_revision!(settings)
        @load_token = Object.new
      end
      writer = EnvWriter.new(settings.protected_keys)
      definitions.zip(read_many(definitions, settings)).each do |secret, result|
        writer.add(*result, { prefix: settings.prefix, region: settings.region }.merge(secret)) if result
      end
      LOCK.synchronize do
        check_revision!(settings)
        raise StaleLoadError, "Load superseded" unless token.equal?(@load_token)

        @owned ||= {}
        scope = definitions.map { |item| [item.fetch(:region, settings.region), item[:name]] }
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
    end
  end
end
