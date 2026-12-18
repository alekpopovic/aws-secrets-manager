# frozen_string_literal: true

module AwsSecretsManager
  # Selects eligible writes and deletions using current ENV and ownership.
  module ConflictDetector
    private

    def resolve_conflicts(overwrite, on_conflict, owned, missing, scope)
      pending = @values.reject do |key, value|
        next true if ENV[key] == value
        next false if overwrite || !ENV.key?(key) || (owned.key?(key) && owned[key].last == ENV[key] && owned[key].first.first(3) == @sources[key].first(3))
        next true if on_conflict == :skip

        raise EnvConflictError, "Environment key already defined"
      end
      unless missing == :keep
        owned.each do |key, (source, previous_value)|
          next if @values.key?(key) || !scope.include?(source.last)
          next if ENV[key] != previous_value || @protected_keys.include?(key)
          raise SecretNotFoundError, "Previously loaded field is missing" if missing == :raise

          pending[key] = nil
        end
      end
      pending
    end
  end
end
