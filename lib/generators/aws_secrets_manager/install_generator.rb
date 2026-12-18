# frozen_string_literal: true

require "rails/generators"

module AwsSecretsManager
  module Generators
    class InstallGenerator < Rails::Generators::Base
      namespace "aws_secrets_manager:install"
      source_root File.expand_path("templates", __dir__)
      desc "Create an AWS Secrets Manager initializer"
      class_option :region, type: :string
      class_option :secret, type: :string

      def create_initializer
        template("initializer.rb.tt", "config/initializers/aws_secrets_manager.rb")
      end
    end
  end
end
