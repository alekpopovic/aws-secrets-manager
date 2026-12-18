# frozen_string_literal: true

module AwsSecretsManager
  module GetSecretValue
    def fetch(name, type: :plaintext, **options)
      definition = Validator.call([options.merge(name: name, type: type)]).first
      read_many([definition]).first&.last
    end

    def fetch_all(secrets = config.secrets)
      definitions = Validator.call(secrets)
      names = definitions.map { |secret| secret[:name] }
      raise ValidationError, "Duplicate names in fetch_all" unless names.uniq == names

      names.zip(read_many(definitions).map { |result| result&.last }).to_h
    end

    def validate!
      config.validate!
      Validator.call(config.secrets)
      true
    end

    def load!(name = nil, type: :plaintext, **options)
      config.validate!
      definitions = name ? [options.merge(name: name, type: type)] : config.secrets
      apply(Validator.call(definitions), overwrite: config.overwrite)
    end

    def reload!
      LOCK.synchronize { @cache = Cache.new }
      load!
    end

    def get_secret_value(input)
      raise ValidationError, "Expected a hash" unless input.is_a?(Hash)

      definitions = Validator.call(input[:secrets] || input["secrets"])
      apply(definitions, overwrite: true)
      definitions
    end

    private

    def apply(definitions, overwrite:)
      token = LOCK.synchronize { @load_token = Object.new }
      writer = EnvWriter.new
      definitions.zip(read_many(definitions)).each do |secret, result|
        writer.add(*result, { prefix: config.prefix, region: config.region }.merge(secret)) if result
      end
      LOCK.synchronize do
        raise StaleLoadError, "Load superseded" unless token.equal?(@load_token)

        @owned ||= {}
        changes = writer.write(overwrite: overwrite, on_conflict: config.on_conflict, owned: @owned)
        changes.each { |key, value| @owned[key] = [writer.sources.fetch(key), value] }
        changes.keys
      end
    end

    def read_many(definitions)
      config.validate!
      cache = LOCK.synchronize { @cache ||= Cache.new }
      key = [config.client, config.client_options, config.region, definitions.map { |item| item.slice(:name, :type, :region, :optional, :version_id, :version_stage) }]
      cache.lookup(key, config.cache_ttl) do
        start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        begin
          read_uncached(definitions)
        ensure
          elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - start
          config.instrumenter&.call(:fetch, count: definitions.size, duration: elapsed, success: $!.nil?)
        end
      end
    end

    def read_uncached(definitions)
      return definitions.map { |secret| read_secret(secret) } unless config.batch

      definitions.each_slice(20).flat_map do |group|
        region = group.first.fetch(:region, config.region)
        eligible = group.all? do |item|
          !item[:version_id] && !item[:version_stage] && item.fetch(:region, config.region) == region
        end
        if eligible && group.size > 1 && group.uniq { |item| item[:name] }.size == group.size
          Fetcher.new(client(region)).batch(group)
        else
          group.map { |item| read_secret(item) }
        end
      end
    end

    def read_secret(secret)
      Fetcher.new(client(secret.fetch(:region, config.region))).fetch(secret)
    end
  end
end
