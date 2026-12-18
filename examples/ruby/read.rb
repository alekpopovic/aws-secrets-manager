# frozen_string_literal: true

require "aws_secrets_manager"

manager = AwsSecretsManager::Manager.new(region: "eu-west-1", client_options: { stub_responses: true })
manager.client.stub_responses(:get_secret_value, secret_string: '{"db":{"port":"5432"}}')
raise "Unexpected type" unless manager.dig("demo", "db", "port", cast: :integer) == 5432

puts "Read successful"
