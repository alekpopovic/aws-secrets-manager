# frozen_string_literal: true

module AwsSecretsManager
  # Selects eligible writes and deletions using current ENV and ownership.
  module ConflictDetector
    # Preview key names using the same decisions as write, without exposing any values.
    def plan(overwrite:, on_conflict: :raise, owned: {}, missing: :keep, scope: [])
      LOCK.synchronize do
        # @type var decisions: Hash[Symbol, Array[String]]
        decisions = { create: [], update: [], skip: [], conflicts: [], remove: [] }
        @values.each do |key, value|
          action = classify(key, value, overwrite, on_conflict, owned)
          decisions[action] << key
        end
        unless missing == :keep
          owned.each do |key, (source, previous_value)|
            next if @values.key?(key) || !scope.include?(source.last)
            next if ENV[key] != previous_value || @protected_keys.include?(key)

            decisions[missing == :raise ? :conflicts : :remove] << key
          end
        end
        decisions
      end
    end

    private

    def classify(key, value, overwrite, on_conflict, owned)
      return :create unless ENV.key?(key)
      return :skip if ENV.fetch(key) == value
      return :update if overwrite || (owned.key?(key) && owned.fetch(key).last == ENV.fetch(key) &&
        owned.fetch(key).first.first(3) == @sources.fetch(key).first(3))

      on_conflict == :skip ? :skip : :conflicts
    end

    def resolve_conflicts(overwrite, on_conflict, owned, missing, scope)
      actions = plan(overwrite: overwrite, on_conflict: on_conflict, owned: owned, missing: missing, scope: scope)
      if actions[:conflicts].any?
        raise SecretNotFoundError, "Previously loaded field is missing" if actions[:conflicts].any? { |key| !@values.key?(key) }

        raise EnvConflictError, "Environment key already defined"
      end
      # @type var pending: Hash[String, String?]
      pending = {}
      (actions[:create] + actions[:update]).each { |key| pending[key] = @values.fetch(key) }
      actions[:remove].each { |key| pending[key] = nil }
      pending
    end
  end
end
