# frozen_string_literal: true

module AwsSecretsManager
  module GetSecretValue
    def fetch(name, type: :plaintext, **options)
      definition = Validator.call([options.merge(name: name, type: type)]).first
      read_secret(definition)&.last
    end

    def fetch_all(secrets)
      Validator.call(secrets).to_h do |secret|
        [secret[:name], read_secret(secret)&.last]
      end
    end

    def get_secret_value(input)
      raise ValidationError, "Expected a hash" unless input.is_a?(Hash)

      definitions = Validator.call(input[:secrets] || input["secrets"])
      writer = EnvWriter.new
      definitions.each do |secret|
        result = read_secret(secret)
        writer.add(*result, secret) if result
      end
      writer.write(overwrite: true)
      definitions
    end

    private

    def read_secret(secret)
      Fetcher.new(client(secret.fetch(:region, config.region))).fetch(secret)
    end
  end
end
