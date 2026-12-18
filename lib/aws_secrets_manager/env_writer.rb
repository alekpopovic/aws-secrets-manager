# frozen_string_literal: true

module AwsSecretsManager
  class EnvWriter
    def initialize
      @values = {}
    end

    def add(name, value, secret = {})
      pairs = value.is_a?(Hash) ? value : { secret.fetch(:as, name) => value }
      pairs.each do |key, item|
        unless item.is_a?(String) || item.is_a?(Numeric) || item == true || item == false
          raise InvalidSecretFormatError, "Expected a scalar value"
        end
        key = normalize(key)
        raise EnvConflictError, "Duplicate environment key" if @values.key?(key)
        raise InvalidSecretFormatError, "ENV cannot store null bytes" if item.to_s.include?("\0")

        @values[key] = item.to_s
      end
    end

    def write(overwrite:, on_conflict: :raise, owned: {})
      LOCK.synchronize do
        pending = @values.reject do |key, value|
          next false if overwrite || !ENV.key?(key) || owned[key] == ENV[key]
          next true if on_conflict == :skip || ENV[key] == value

          raise EnvConflictError, "Environment key already defined"
        end
        previous = pending.keys.to_h { |key| [key, ENV[key]] }
        begin
          ENV.update(pending)
        rescue StandardError
          previous.each { |key, value| ENV[key] = value }
          raise InvalidSecretFormatError, "Environment update failed", cause: nil
        end
        pending
      end
    end

    private

    def normalize(key)
      key = key.gsub(/([A-Z]+)([A-Z][a-z])/, '\1_\2').gsub(/([a-z\d])([A-Z])/, '\1_\2')
      key = key.gsub(/[^a-zA-Z0-9_]+/, "_").upcase
      raise InvalidSecretFormatError, "Invalid environment key" unless key.match?(/\A[A-Z_][A-Z_0-9]*\z/)

      key
    end
  end
end
