# frozen_string_literal: true

module AwsSecretsManager
  module GetSecretValue
    include Plaintext
    include KeyValue

    def get_secret_value(input)
      raise ValidationError, "Expected a hash" unless input.is_a?(Hash)

      Validator.call(input[:secrets] || input["secrets"]).each do |secret|
        if secret[:type] == Config::PLAINTEXT
          plaintext(name: secret[:name])
        else
          key_value(name: secret[:name])
        end
      end
    end
  end
end
