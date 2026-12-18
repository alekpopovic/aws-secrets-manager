# frozen_string_literal: true

module AwsSecretsManager
  module GetSecretValue
    include BatchFetcher
    include Instrumentation
    include Loader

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
  end
end
