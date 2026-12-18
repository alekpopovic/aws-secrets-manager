# frozen_string_literal: true

module AwsSecretsManager
  # Metadata and payload of one cached result.
  CacheEntry = Struct.new(:expires, :discard, :value, :bytes) do
    include Redacted
  end

  # LRU storage. The owning cache serializes all operations.
  class CacheStore
    include Redacted

    attr_reader :bytes, :entries

    def initialize
      @entries = {}
      @bytes = 0
      @next_expiry = Float::INFINITY
    end

    # Sweep only once the first retained entry is due.
    def expire(time)
      return if time < @next_expiry

      @next_expiry = Float::INFINITY
      @entries.delete_if do |_, entry|
        if entry.discard <= time
          @bytes -= entry.bytes
          true
        else
          @next_expiry = entry.discard if entry.discard < @next_expiry
          false
        end
      end
    end

    # Remove one entry and release its byte budget.
    def delete(key)
      entry = @entries.delete(key)
      @bytes -= entry.bytes if entry
    end

    # Store a result and evict the oldest entries over budget.
    def put(key, entry, settings)
      delete(key)
      return 0 if settings.cache_max_bytes && entry.bytes > settings.cache_max_bytes

      @bytes += entry.bytes
      @entries[key] = entry
      @next_expiry = entry.discard if entry.discard < @next_expiry
      count = 0
      while @entries.size > settings.cache_size || (settings.cache_max_bytes && @bytes > settings.cache_max_bytes)
        _, removed = @entries.shift || raise("Inconsistent cache size")
        @bytes -= removed.bytes
        count += 1
      end
      count
    end
  end
end
