# frozen_string_literal: true

require "json"
require "zeitwerk"
require "aws-sdk-secretsmanager"
require "active_support/inflector"
require_relative "aws_secrets_manager/errors"

loader = Zeitwerk::Loader.for_gem(warn_on_extra_files: false)
loader.setup

module AwsSecretsManager
  include Config
  extend Client
  extend GetSecretValue
end
