# frozen_string_literal: true

module AwsSecretsManager
  # Stages normalized environment changes and restores old values on write failure.
  class EnvWriter
    include Redacted
    include ConflictDetector
    include KeyNormalizer

    attr_reader :sources, :skipped_conflicts

    def initialize(protected_keys = [], max_keys: 1000)
      @max_keys = max_keys
      @protected_keys = protected_keys.map(&:upcase)
      @values = {}
      @sources = {}
    end

    # Stage fields for a single secret and reject duplicate target names.
    def add(name, value, secret = {})
      # @type var pairs: Hash[String, untyped]
      pairs = value.is_a?(Hash) ? value : Hash[secret.fetch(:as, name), value]
      pairs = flatten(pairs) if secret[:flatten]
      pairs.each do |key, item|
        next if secret[:only] && !secret[:only].include?(key)

        source = [secret[:region], secret.fetch(:name, name), key].map { |part| part&.dup&.freeze }
        source << (secret.except(:configured) if secret[:configured])
        key = secret.fetch(:mapping, Hash.new).fetch(key, key)
        unless item.is_a?(String) || item.is_a?(Numeric) || item == true || item == false
          raise InvalidSecretFormatError, "Expected a scalar value"
        end
        key = normalize("#{secret[:prefix]}#{key}")
        raise EnvConflictError, "Protected environment key" if @protected_keys.include?(key)
        raise EnvConflictError, "Duplicate environment key" if @values.key?(key)
        raise InvalidSecretFormatError, "ENV cannot store null bytes" if item.to_s.include?("\0")

        raise InvalidSecretFormatError, "ENV key limit exceeded" if @values.size >= @max_keys
        @sources[key] = source
        @values[key] = item.to_s
      end
    end

    # Apply staged changes and return written key and value pairs.
    def write(overwrite:, on_conflict: :raise, owned: {}, missing: :keep, scope: [])
      LOCK.synchronize do
        pending = resolve_conflicts(overwrite, on_conflict, owned, missing, scope)
        @skipped_conflicts = @values.count { |key, value| !pending.key?(key) && ENV[key] != value }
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
  end
end
