# frozen_string_literal: true

module AwsSecretsManager
  class EnvWriter
    include Redacted

    attr_reader :sources

    def initialize(protected_keys = [])
      @protected_keys = protected_keys.map(&:upcase)
      @values = {}
      @sources = {}
    end

    def add(name, value, secret = {})
      pairs = value.is_a?(Hash) ? value : { secret.fetch(:as, name) => value }
      pairs = flatten(pairs) if secret[:flatten]
      pairs.each do |key, item|
        next if secret[:only] && !secret[:only].include?(key)

        source = [secret[:region], secret.fetch(:name, name), key].map { |part| part&.dup&.freeze }
        key = secret.fetch(:mapping, {}).fetch(key, key)
        unless item.is_a?(String) || item.is_a?(Numeric) || item == true || item == false
          raise InvalidSecretFormatError, "Expected a scalar value"
        end
        key = normalize("#{secret[:prefix]}#{key}")
        raise EnvConflictError, "Protected environment key" if @protected_keys.include?(key)
        raise EnvConflictError, "Duplicate environment key" if @values.key?(key)
        raise InvalidSecretFormatError, "ENV cannot store null bytes" if item.to_s.include?("\0")

        @sources[key] = source
        @values[key] = item.to_s
      end
    end

    def write(overwrite:, on_conflict: :raise, owned: {}, missing: :keep, scope: [])
      LOCK.synchronize do
        pending = @values.reject do |key, value|
          next true if ENV[key] == value
          next false if overwrite || !ENV.key?(key) || owned[key] == [@sources[key], ENV[key]]
          next true if on_conflict == :skip

          raise EnvConflictError, "Environment key already defined"
        end
        unless missing == :keep
          owned.each do |key, (source, previous_value)|
            next if @values.key?(key) || !scope.include?(source.first(2))
            next if ENV[key] != previous_value || @protected_keys.include?(key)
            raise SecretNotFoundError, "Previously loaded field is missing" if missing == :raise

            pending[key] = nil
          end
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

    def flatten(pairs, path = [], output = {})
      pairs.each do |key, item|
        parts = path + [key]
        if item.is_a?(Hash)
          flatten(item, parts, output)
        else
          name = parts.join(".")
          raise EnvConflictError, "Ambiguous nested key" if output.key?(name)

          output[name] = item
        end
      end
      output
    end

    def normalize(key)
      key = key.gsub(/([A-Z]+)([A-Z][a-z])/, '\1_\2').gsub(/([a-z\d])([A-Z])/, '\1_\2')
      key = key.gsub(/[^a-zA-Z0-9_]+/, "_").upcase
      raise InvalidSecretFormatError, "Invalid environment key" unless key.match?(/\A[A-Z_][A-Z_0-9]*\z/)

      key
    end
  end
end
