# frozen_string_literal: true

module AwsSecretsManager
  # Resolve identifiers and coordinate the configured cache with regional reads.
  module SecretReader
    # @type instance: AwsSecretsManager::Manager
    include BatchFetcher
    include Instrumentation

    private

    def active_cache
      if @cache_revision != config.revision
        @cache = Cache.new
        @cache_revision = config.revision
      end
      @cache ||= Cache.new
    end

    def read_many(definitions, settings = snapshot, force: false)
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + settings.operation_timeout if settings.operation_timeout
      cache = @lock.synchronize do
        check_revision!(settings)
        settings.shared_cache || active_cache
      end
      keys = definitions.map do |item|
        settings.immutable(item.slice(:cache_ttl, :name, :type, :optional, :version_id, :version_stage)
          .merge(name: settings.identifier(item[:name]), region: item.fetch(:region, settings.region), revision: settings.revision))
      end
      results = cache.lookup(keys, settings, force: force) do |missing|
        measure(settings, :fetch, missing.size) { read_uncached(missing, settings, deadline) }
      end
      definitions.zip(results).map do |definition, result|
        schema = definition[:schema]
        schema && result ? [result.first, schema.apply(result.last)] : result
      end
    end
  end
end
