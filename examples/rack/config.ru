# frozen_string_literal: true

require "aws_secrets_manager"

AwsSecretsManager.config.secret(ENV.fetch("AWS_SECRET_NAME"), as: "APP_TOKEN")
AwsSecretsManager.load!
run lambda { |_env|
  ready = AwsSecretsManager.health[:status] == :healthy
  [ready ? 200 : 503, { "content-type" => "text/plain" }, [ready ? "ready" : "unavailable"]]
}
