# frozen_string_literal: true

module AwsSecretsManager
  class Railtie < Rails::Railtie
    generators do
      require_relative "../generators/aws_secrets_manager/install_generator"
    end
  end
end
