# frozen_string_literal: true

module AwsSecretsManager
  class Cache
    include Redacted

    def initialize
      @entries = {}
      @hits = @misses = 0
    end

    def invalidate(name)
      LOCK.synchronize { @entries.delete_if { |key, _| key[:name] == name } }
    end

    def stats
      LOCK.synchronize do
        expire
        { cache_entries: @entries.size, cache_hits: @hits, cache_misses: @misses }
      end
    end

    def lookup(keys, settings)
      return yield(keys) if settings.cache_ttl.zero?

      found = LOCK.synchronize do
        expire
        @entries.slice(*keys)
      end
      missing = keys.uniq - found.keys
      LOCK.synchronize do
        @hits += keys.size - missing.size
        @misses += missing.size
      end
      unless missing.empty?
        results = yield(missing)
        expires = Process.clock_gettime(Process::CLOCK_MONOTONIC) + settings.cache_ttl
        LOCK.synchronize do
          missing.zip(results).each do |key, value|
            found[key] = [expires, value]
            @entries[key] = found[key] if value
          end
          @entries.shift while @entries.size > settings.cache_size
        end
      end
      keys.map { |key| copy(found.fetch(key).last) }
    end

    private

    def expire
      now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      @entries.delete_if { |_, entry| entry.first <= now }
    end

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
