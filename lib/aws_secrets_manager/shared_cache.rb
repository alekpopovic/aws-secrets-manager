# frozen_string_literal: true

require "digest/sha2"
require "securerandom"

module AwsSecretsManager
  # Encrypted read-through storage scoped to one application and credential boundary.
  class SharedCache
    include Redacted

    class << self
      # Build a cache around a Redis-compatible client with GET and SET PX.
      def redis(client, namespace:, encryptor:)
        new(client, namespace, encryptor, :redis)
      end

      # Build a cache around a shared ActiveSupport cache store.
      def rails(store, namespace:, encryptor:)
        new(store, namespace, encryptor, :rails)
      end
    end

    def initialize(store, namespace, encryptor, backend)
      methods = backend == :redis ? [:get, :set] : [:read, :write]
      unless methods.all? { |method| store.respond_to?(method) } && Validator.string?(namespace) &&
          encryptor.respond_to?(:encrypt_and_sign) && encryptor.respond_to?(:decrypt_and_verify)
        raise ConfigurationError, "Expected a shared store, namespace and authenticated encryptor"
      end

      @store = store
      @namespace = namespace.dup.freeze
      @encryptor = encryptor
      @backend = backend
    end
    private_class_method :new

    # Rotate a generation instead of enumerating variants or flushing the store.
    def invalidate(name = nil)
      write(address("generation", name), SecureRandom.uuid, 86_400)
    rescue StandardError
      raise FetchError, "Shared cache invalidation failed", cause: nil
    end

    # Read only positive entries. Preserve grouped SDK reads for misses.
    def lookup(keys, settings, force: false)
      keys.map { |key| key[:name] }.uniq.each { |name| invalidate(name) } if force
      locations = Hash.new
      values = Hash.new
      keys.uniq.each do |key|
        ttl = key.fetch(:cache_ttl, settings.cache_ttl)
        next if ttl.zero?

        location = location_for(key, settings, ttl)
        locations[key] = location
        cached = read(location) unless force
        values[key] = cached if cached
      rescue StandardError
        Instrumentation.emit(settings, :shared_cache_error, success: false)
      end

      missing = keys.uniq - values.keys
      Instrumentation.emit(settings, :cache_hit, count: values.size) unless values.empty?
      unless missing.empty?
        Instrumentation.emit(settings, :cache_miss, count: missing.size)
        missing.zip(yield(missing)).each do |key, result|
          values[key] = result
          next unless result && locations[key]

          ttl = key.fetch(:cache_ttl, settings.cache_ttl)
          ttl *= 1 - settings.ttl_jitter * settings.random.call if settings.ttl_jitter.positive?
          store_result(locations.fetch(key), result, ttl, settings)
        end
      end
      keys.map { |key| values.fetch(key) }
    end

    private

    def address(*fields)
      "asm:v1:#{Digest::SHA256.hexdigest(JSON.generate([@namespace, *fields]))}"
    end

    def get(key)
      @backend == :redis ? @store.get(key) : @store.read(key)
    end

    def write(key, value, ttl)
      saved = if @backend == :redis
        @store.set(key, value, px: (ttl * 1000).ceil)
      else
        @store.write(key, value, expires_in: ttl)
      end
      raise FetchError, "Shared cache write failed" unless saved
    end

    def generation(name)
      key = address("generation", name)
      current = get(key)
      return current if current

      token = SecureRandom.uuid
      write(key, token, 86_400)
      token
    end

    def location_for(key, settings, ttl)
      address("entry", generation(nil), generation(key[:name]), key[:name], key[:region], key[:type],
        key[:version_id], key[:version_stage], !!key[:optional], ttl, settings.ttl_jitter,
        settings.max_secret_size, settings.max_json_depth, settings.failover_regions[key[:region]])
    end

    def read(location)
      ciphertext = get(location)
      return unless ciphertext

      payload = @encryptor.decrypt_and_verify(ciphertext, purpose: location)
      return unless payload

      name, binary, value = JSON.parse(payload, max_nesting: 101)
      [name, binary ? value.unpack1("m0") : value]
    end

    def store_result(location, result, ttl, settings)
      name, value = result
      binary = value.is_a?(String) && value.encoding == Encoding::BINARY
      payload = JSON.generate([name, binary, binary ? [value].pack("m0") : value], max_nesting: 101)
      ciphertext = @encryptor.encrypt_and_sign(payload, purpose: location, expires_in: ttl)
      write(location, ciphertext, ttl)
    rescue StandardError
      Instrumentation.emit(settings, :shared_cache_error, success: false)
    end
  end
end
