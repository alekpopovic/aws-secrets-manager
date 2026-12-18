# frozen_string_literal: true

module AwsSecretsManager
  # Commits staged values after checking the current configuration revision.
  module Loader
    # @type instance: AwsSecretsManager::Manager
    include Projection
    include LoadTransaction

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
        if (settings.strict || settings.require_allowlist) && item[:type] == "key_value" && item.fetch(:only, Array.new).empty?
          raise ValidationError, "An explicit field allowlist is required"
        end
        sample = if item[:type] == "key_value"
          item.fetch(:only, Array.new).to_h { |key| [key, ""] }
        else
          ""
        end
        preview.add(item[:name], sample, { prefix: settings.prefix }.merge(item))
      end
    end

    def stage(definitions, settings, configured)
      projections = projections_for(definitions, settings)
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
