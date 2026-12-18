# frozen_string_literal: true

module AwsSecretsManager
  module GetSecretValue
    def fetch(name, type: :plaintext, **options)
      definition = Validator.call([options.merge(name: name, type: type)]).first
      read_secret(definition)&.last
    end

    def fetch_all(secrets = config.secrets)
      Validator.call(secrets).to_h do |secret|
        [secret[:name], read_secret(secret)&.last]
      end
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
      writer = EnvWriter.new
      definitions.each do |secret|
        result = read_secret(secret)
        writer.add(*result, { prefix: config.prefix }.merge(secret)) if result
      end
      LOCK.synchronize do
        @owned ||= {}
        changes = writer.write(overwrite: overwrite, on_conflict: config.on_conflict, owned: @owned)
        @owned.merge!(changes)
        changes.keys
      end
    end

    def read_secret(secret)
      Fetcher.new(client(secret.fetch(:region, config.region))).fetch(secret)
    end
  end
end
