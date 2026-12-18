# frozen_string_literal: true

module AwsSecretsManager
  class Cache
    include Redacted

    def initialize
      @entries = {}
    end

    def lookup(key, ttl)
      return yield if ttl.zero?

      now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      cached = LOCK.synchronize do
        @entries.delete_if { |_, entry| entry.first <= now }
        @entries[key]
      end
      return copy(cached.last) if cached

      value = yield
      LOCK.synchronize { @entries[copy(key)] = [now + ttl, copy(value)] } unless value.include?(nil)
      value
    end

    private

    def copy(value)
      case value
      when Hash then value.transform_values { |item| copy(item) }
      when Array then value.map { |item| copy(item) }
      when String then value.dup
      else value
      end
    end
  end
end
