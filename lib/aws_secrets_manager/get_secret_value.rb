# frozen_string_literal: true

module AwsSecretsManager
  module GetSecretValue
    def fetch(name, type: :plaintext, **options)
      definition = Validator.call([options.merge(name: name, type: type)]).first
      read_many([definition]).first&.last
    end

    def fetch_all(secrets = nil)
      settings = snapshot
      definitions = Validator.call(secrets || settings.secrets)
      names = definitions.map { |secret| secret[:name] }
      raise ValidationError, "Duplicate names in fetch_all" unless names.uniq == names

      names.zip(read_many(definitions, settings).map { |result| result&.last }).to_h
    end

    def validate!
      config.validate!
      Validator.call(config.secrets)
      true
    end

    def load!(name = nil, type: :plaintext, **options)
      settings = snapshot
      definitions = name ? [options.merge(name: name, type: type)] : settings.secrets
      apply(Validator.call(definitions), settings, overwrite: settings.overwrite, configured: name.nil?)
    end

    def reload!
      LOCK.synchronize { @cache = Cache.new }
      load!
    end

    def get_secret_value(input)
      raise ValidationError, "Expected a hash" unless input.is_a?(Hash)

      definitions = Validator.call(input[:secrets] || input["secrets"])
      apply(definitions, snapshot, overwrite: true)
      definitions
    end

    private

    def snapshot
      LOCK.synchronize do
        config.validate!
        config.dup.freeze
      end
    end

    def check_revision!(settings)
      raise StaleLoadError, "Configuration changed" unless settings.revision.equal?(config.revision)
    end

    def apply(definitions, settings, overwrite:, configured: false)
      token = LOCK.synchronize do
        check_revision!(settings)
        @load_token = Object.new
      end
      writer = EnvWriter.new(settings.protected_keys)
      definitions.zip(read_many(definitions, settings)).each do |secret, result|
        writer.add(*result, { prefix: settings.prefix, region: settings.region }.merge(secret)) if result
      end
      LOCK.synchronize do
        check_revision!(settings)
        raise StaleLoadError, "Load superseded" unless token.equal?(@load_token)

        @owned ||= {}
        scope = definitions.map { |item| [item.fetch(:region, settings.region), item[:name]] }
        changes = writer.write(overwrite: overwrite, on_conflict: settings.on_conflict, owned: @owned,
          missing: configured ? settings.on_missing : :keep, scope: scope)
        changes.each do |key, value|
          if value.nil?
            @owned.delete(key)
          else
            @owned[key] = [writer.sources.fetch(key), value]
          end
        end
        changes.keys
      end
    end

    def read_many(definitions, settings = snapshot)
      cache = LOCK.synchronize do
        check_revision!(settings)
        @cache ||= Cache.new
      end
      key = [settings.client, settings.client_options, settings.region, definitions.map { |item| item.slice(:name, :type, :region, :optional, :version_id, :version_stage) }]
      cache.lookup(key, settings.cache_ttl) do
        start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        begin
          read_uncached(definitions, settings)
        ensure
          elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - start
          report_event(settings, count: definitions.size, duration: elapsed, success: $!.nil?)
        end
      end
    end

    def report_event(settings, **metadata)
      settings.instrumenter&.call(:fetch, **metadata)
    rescue StandardError => e
      begin
        settings.instrumentation_error&.call(e.class)
      rescue StandardError
        nil
      end
    end

    def read_uncached(definitions, settings)
      return definitions.map { |secret| read_secret(secret, settings) } unless settings.batch

      definitions.each_slice(20).flat_map do |group|
        region = group.first.fetch(:region, settings.region)
        eligible = group.all? do |item|
          !item[:version_id] && !item[:version_stage] && item.fetch(:region, settings.region) == region
        end
        if eligible && group.size > 1 && group.uniq { |item| item[:name] }.size == group.size
          Fetcher.new(connection(region, settings)).batch(group)
        else
          group.map { |item| read_secret(item, settings) }
        end
      end
    end

    def connection(region, settings)
      LOCK.synchronize do
        check_revision!(settings)
        client(region)
      end
    end

    def read_secret(secret, settings)
      Fetcher.new(connection(secret.fetch(:region, settings.region), settings)).fetch(secret)
    end
  end
end
