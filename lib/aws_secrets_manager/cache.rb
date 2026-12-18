# frozen_string_literal: true

module AwsSecretsManager
  # Bounded per-manager cache with coalesced concurrent reads.
  class Cache
    include Redacted

    def initialize
      @lock = Monitor.new
      @store = CacheStore.new
      @entries = @store.entries
      @flight = SingleFlight.new
      @busy = {}
      @ready = @lock.new_cond
      @hits = @misses = @evictions = 0
    end

    # Drop all versions of one name, including pending cache fills.
    def invalidate(name)
      @flight.invalidate(name)
      @lock.synchronize do
        @entries.keys.each { |key| @store.delete(key) if key[:name] == name }
        @busy.delete_if { |key, _| key[:name] == name }
        @ready.broadcast
      end
    end

    # Return cache and request counts and refresh status without secret data.
    def stats
      @lock.synchronize do
        expire
        { cached_string_bytes: @store.bytes,
          cache_entries: @entries.size, cache_evictions: @evictions, cache_hits: @hits, cache_misses: @misses }
      end
    end

    # Report remaining lifetime for each fresh variant of the requested name.
    def info(name)
      @lock.synchronize do
        time = now
        expire
        @entries.filter_map do |key, entry|
          next unless key[:name] == name && entry.expires > time

          { ttl: entry.expires - time, expires_at: Time.now + (entry.expires - time),
            bytes: entry.bytes, negative: entry.value.nil?, type: key[:type], region: key[:region] }
        end
      end
    end

    # Yield missing keys and return independent copies in request order.
    def lookup(keys, settings, force: false)
      wait_time = [settings.cache_wait_timeout, settings.operation_timeout].compact.min
      if settings.negative_cache_ttl.zero? && keys.all? { |key| key.fetch(:cache_ttl, settings.cache_ttl).zero? }
        return yield(keys) unless settings.coalesce

        return copy(@flight.call(keys, wait_time) { yield(keys) })
      end

      @clock ||= settings.clock
      token = Object.new
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + wait_time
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
        force ? Hash.new : @entries.slice(*keys).select { |_, entry| entry.expires > now }
      end
      missing = keys.uniq - found.keys
      @lock.synchronize do
        @hits += keys.size - missing.size
        @misses += missing.size
      end
      hits = keys.size - missing.size
      Instrumentation.emit(settings, :cache_hit, count: hits) if hits.positive?
      Instrumentation.emit(settings, :cache_miss, count: missing.size) unless missing.empty?
      unless missing.empty?
        begin
          results = yield(missing)
        rescue TransientError
          stale = @lock.synchronize do
            expire
            @entries.slice(*missing)
          end
          raise unless missing.one? && settings.stale_if_error.positive? && stale.size == missing.size

          return keys.map { |key| copy(found.fetch(key) { stale.fetch(key) }.value) }
        rescue AwsSecretsManager::Error
          @lock.synchronize { missing.each { |key| @store.delete(key) if @busy[key]&.last == token } }
          raise
        end
        evicted = 0
        fetched_at = now
        @lock.synchronize do
          missing.zip(results).each do |key, value|
            ttl = key.fetch(:cache_ttl, settings.cache_ttl)
            ttl = settings.negative_cache_ttl unless value
            ttl *= 1 - settings.ttl_jitter * settings.random.call if settings.ttl_jitter.positive?
            found[key] = CacheEntry.new(fetched_at + ttl, fetched_at + ttl + (value ? settings.stale_if_error : 0), value, string_bytes(value))
            next unless @busy[key]&.last == token

            @store.delete(key)
            evicted += @store.put(key, found[key], settings) if ttl.positive?
          end
          @evictions += evicted
        end
        Instrumentation.emit(settings, :cache_eviction, count: evicted) if evicted.positive?
      end
      keys.map { |key| copy(found.fetch(key).value) }
    ensure
      if token
        @lock.synchronize do
          keys.each { |key| @busy.delete(key) if @busy[key]&.last == token }
          @ready.broadcast
        end
      end
    end

    private

    def string_bytes(value)
      case value
      when String then value.bytesize
      when Array then value.sum { |item| string_bytes(item) }
      when Hash then value.sum { |key, item| key.bytesize + string_bytes(item) }
      else 0
      end
    end

    def now
      @clock ? @clock.call : Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end

    def expire
      @store.expire(now)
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
