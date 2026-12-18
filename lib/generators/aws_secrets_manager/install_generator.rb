# frozen_string_literal: true

require "rails/generators"
require "json"

module AwsSecretsManager
  # Rails generator entry points.
  module Generators
    # Creates a Rails initializer and optional YAML definitions.
    class InstallGenerator < Rails::Generators::Base
      namespace "aws_secrets_manager:install"
      source_root File.expand_path("templates", __dir__)
      desc "Create an AWS Secrets Manager initializer"
      class_option :region, type: :string
      class_option :secret, type: :string
      class_option :prefix, type: :string
      class_option :cache_ttl, type: :numeric, default: 0
      class_option :strict, type: :boolean, default: false
      class_option :only, type: :array, default: []
      class_option :yaml, type: :boolean, default: false

      # Render the selected templates under the application config directory.
      def create_initializer
        if options[:strict] && (options[:prefix].to_s.strip.empty? || options[:only].empty?)
          raise Thor::Error, "Strict mode requires --prefix and --only"
        end
        template("secrets_manager.yml.tt", "config/secrets_manager.yml") if options[:yaml]
        template("initializer.rb.tt", "config/initializers/aws_secrets_manager.rb")
      end
    end
  end
end
