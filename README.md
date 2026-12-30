[![AWS Secrets Manager for Ruby](https://raw.githubusercontent.com/alekpopovic/aws-secrets-manager/main/brand/banner.png)](https://www.alekpopovic.com/aws-secrets-manager/)

# AWS Secrets Manager for Ruby

[![Ruby](https://github.com/alekpopovic/aws-secrets-manager/actions/workflows/main.yml/badge.svg)](https://github.com/alekpopovic/aws-secrets-manager/actions/workflows/main.yml)
[![Gem version](https://img.shields.io/gem/v/aws-secrets-manager?color=bb123b)](https://rubygems.org/gems/aws-secrets-manager)
[![Ruby 3.3+](https://img.shields.io/badge/Ruby-3.3%2B-bb123b)](GUIDE.md#installation)
[![MIT](https://img.shields.io/badge/license-MIT-464658)](LICENSE.txt)

Read plaintext, JSON and binary secrets in Ruby, Rails and Rack. Fetch individual fields, validate types and cache reads. When an application needs environment variables, preview the selected keys before loading them.

**[Documentation](https://www.alekpopovic.com/aws-secrets-manager/)** · [Wiki](https://github.com/alekpopovic/aws-secrets-manager/wiki) · [API reference](https://www.alekpopovic.com/aws-secrets-manager/api/) · [Releases](https://github.com/alekpopovic/aws-secrets-manager/releases) · [GitHub Packages](https://github.com/alekpopovic/aws-secrets-manager/packages)

## Install

```sh
bundle add aws-secrets-manager
```

Requires Ruby 3.3 or newer. The only runtime dependency is the AWS Secrets Manager SDK. Upgrading from 1.x? Read the [migration guide](MIGRATION.md) first.

## New in 2.4

Start an [asynchronous read](GUIDE.md#asynchronous-reads), check a [regional circuit](CONFIGURATION.md#regional-circuits), or [invalidate after rotation](ROTATION.md#version-checkpoints). Applications with multiple processes can opt into an [encrypted shared cache](CACHING.md#shared-cache). Rails also supports [boot-time preloading](GUIDE.md#rails).

## Typed reads

```ruby
require "aws_secrets_manager"

manager = AwsSecretsManager::Manager.new(region: "eu-west-1", env_enabled: false,
  cache_ttl: 120, client_options: { stub_responses: true })
manager.config.secret("app/db", type: :key_value) do |fields|
  fields.string(:host, required: true)
  fields.integer(:port, default: 5432)
end
manager.client.stub_responses(:get_secret_value, secret_string: '{"host":"localhost"}')
raise "Unexpected port" unless manager.fetch_all.fetch("app/db").fetch("port") == 5432
manager.close
```

The example runs offline. Remove stub settings for AWS. See [Hanami](examples/hanami/secrets.rb) for a read-only provider and [ActiveRecord](examples/rails/rotation.rb) for a controlled connection change.

## Read from AWS

Configure a workload role and region using the [authentication guide](GUIDE.md#authentication). Select a single field to keep it out of the process environment.

```ruby
require "aws_secrets_manager"

store = AwsSecretsManager::Manager.new(region: "eu-west-1", env_enabled: false)
port = store.fetch_key("prod/database", "port", cast: :integer)
```

Use synthetic values in tests. Keep secret values and raw SDK responses out of logs.

## Find your guide

| Task | Start here |
| --- | --- |
| Set up an application | [Ruby and Rack](GUIDE.md#ruby-and-rack-startup) · [Rails](GUIDE.md#rails) · [YAML](GUIDE.md#yaml) · [Examples](GUIDE.md#examples) |
| Choose access and types | [IAM](AWS_IAM.md) · [Configuration](CONFIGURATION.md) · [Architecture](ARCHITECTURE.md) |
| Inspect a deployment | [CLI](CLI.md) · [Observability](OBSERVABILITY.md) · [Troubleshooting](TROUBLESHOOTING.md) |
| Tune reads and refresh | [Caching](CACHING.md) · [Rotation](ROTATION.md) · [Performance](PERFORMANCE.md) · [Benchmarks](BENCHMARKS.md) |
| Maintain an installation | [FAQ](FAQ.md) · [Changelog](CHANGELOG.md) · [Roadmap](ROADMAP.md) |

## Contribute

See the [development guide](CONTRIBUTING.md), [code of conduct](CODE_OF_CONDUCT.md) and [security policy](SECURITY.md). The gem is available under the [MIT license](LICENSE.txt).

[Brand assets](brand/README.md) · [Source examples](examples/) · [Report a bug](https://github.com/alekpopovic/aws-secrets-manager/issues/new/choose) · [Ask a question](https://github.com/alekpopovic/aws-secrets-manager/discussions/categories/q-a)
