# frozen_string_literal: true

module AwsSecretsManager
  # Bounded per-manager cache with coalesced concurrent reads.
  class Cache
    include Redacted

    def initialize
      @lock = Monitor.new
      @entries = {}
      @busy = {}
      @ready = @lock.new_cond
      @hits = @misses = @evictions = 0
    end

    # Drop all versions of one name, including pending cache fills.
    def invalidate(name)
      @lock.synchronize do
        @entries.delete_if { |key, _| key[:name] == name }
        @busy.delete_if { |key, _| key[:name] == name }
        @ready.broadcast
      end
    end

    # Return cache and request counts and refresh status without secret data.
    def stats
      @lock.synchronize do
        expire
        { cache_entries: @entries.size, cache_evictions: @evictions, cache_hits: @hits, cache_misses: @misses }
      end
    end

    # Yield missing keys and return independent copies in request order.
    def lookup(keys, settings)
      return yield(keys) if keys.all? { |key| key.fetch(:cache_ttl, settings.cache_ttl).zero? }

      token = Object.new
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + settings.cache_wait_timeout
      @lock.synchronize do
        while keys.any? { |key| @busy.key?(key) }
          raise ConfigurationError, "Recursive cache read" if @busy.values.any? { |thread, _| thread == Thread.current }

          remaining = deadline - Process.clock_gettime(Process::CLOCK_MONOTONIC)
          raise FetchError, "Cache wait timed out" unless remaining.positive?

          @ready.wait(remaining)
        end
        keys.each { |key| @busy[key] = [Thread.current, token] }
      end
      found = @lock.synchronize do
        expire
        keys.uniq.each { |key| @entries[key] = @entries.delete(key) if @entries.key?(key) }
        @entries.slice(*keys)
      end
      missing = keys.uniq - found.keys
      @lock.synchronize do
        @hits += keys.size - missing.size
        @misses += missing.size
      end
      unless missing.empty?
        results = yield(missing)
        now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        @lock.synchronize do
          missing.zip(results).each do |key, value|
            ttl = key.fetch(:cache_ttl, settings.cache_ttl)
            found[key] = [now + ttl, value]
            @entries[key] = found[key] if value && ttl.positive? && @busy[key]&.last == token
          end
          while @entries.size > settings.cache_size
            @entries.shift
            @evictions += 1
          end
        end
      end
      keys.map { |key| copy(found.fetch(key).last) }
    ensure
      if token
        @lock.synchronize do
          keys.each { |key| @busy.delete(key) if @busy[key]&.last == token }
          @ready.broadcast
        end
      end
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
