# frozen_string_literal: true

require "open3"
require "rbconfig"
require "rack"
require "aws_secrets_manager"

# Run the self-contained introductory example in a fresh Ruby process.
code = File.read("README.md").split("## Typed reads", 2).last[/```ruby\n(.*?)```/m, 1]
abort "Missing introduction" unless code && system(RbConfig.ruby, "-Ilib", "-e", code)
async_example = File.read("GUIDE.md").split("## Asynchronous reads", 2).last[/```ruby\n(.*?)```/m, 1]
abort "Missing async example" unless async_example && system(RbConfig.ruby, "-Ilib", "-e", async_example)
cli = [RbConfig.ruby, "-Ilib", "exe/aws-secrets-manager"]
%w[validate list].each do |command|
  output, status = Open3.capture2(*cli, command, "--json", "-c", "examples/docker/secrets.yml")
  abort "CLI example failed" unless status.success? && JSON.parse(output)
end
Aws.config[:secretsmanager] = { stub_responses: { get_secret_value: { secret_string: "fixture" } } }
ENV["AWS_SECRET_NAME"] = "fixture"
ENV["AWS_REGION"] = "eu-west-1"
app = Rack::Builder.parse_file("examples/rack/config.ru")
abort "Rack example failed" unless Rack::MockRequest.new(app).get("/ready").status == 200
