# frozen_string_literal: true

require "json"
require "monitor"
require "zeitwerk"
require "aws-sdk-secretsmanager"
require "active_support/inflector"
require_relative "aws_secrets_manager/errors"

loader = Zeitwerk::Loader.for_gem(warn_on_extra_files: false)
loader.setup

module AwsSecretsManager
  LOCK = Monitor.new
  extend Config
  extend Client
  extend GetSecretValue
end
