# aws-secrets-manager

[![Ruby](https://github.com/alekpopovic/aws-secrets-manager/actions/workflows/main.yml/badge.svg)](https://github.com/alekpopovic/aws-secrets-manager/actions/workflows/main.yml)

Read plaintext, JSON and binary secrets in Ruby, Rails or Rack. Use `fetch` for direct access or `load!` to populate selected environment variables.

## Installation

The examples target the 2.0 prerelease on main. Until it ships, add this line to your Gemfile and commit your application's lockfile.

```ruby
gem "aws-secrets-manager", github: "alekpopovic/aws-secrets-manager", branch: "main"
```

Run `bundle install`. CI exercises Ruby 3.3, 3.4 and 4.0 with Rails 7.2, 8.0 and 8.1 respectively. The only runtime gem dependency is the Secrets Manager SDK.

## Authentication

Use the SDK credential provider chain, preferably a workload role. Set AWS_REGION or configure a region in Ruby. Grant [GetSecretValue](https://docs.aws.amazon.com/secretsmanager/latest/apireference/API_GetSecretValue.html) on each required secret. Batch reads also require [BatchGetSecretValue](https://docs.aws.amazon.com/secretsmanager/latest/apireference/API_BatchGetSecretValue.html). Customer-managed encryption keys require kms:Decrypt. Keep credentials and secret values out of source control and logs.

## Reading values

```ruby
require "aws_secrets_manager"

password = AwsSecretsManager.fetch("prod/password")
db = AwsSecretsManager.fetch("prod/db", type: :key_value)
host = db.fetch("host")
certificate = AwsSecretsManager.fetch("prod/cert", type: :binary)
previous = AwsSecretsManager.fetch("prod/token", version_stage: "AWSPREVIOUS")
```

JSON reads preserve original keys and types. Binary reads return raw bytes. Optional missing secrets return nil. Access errors still raise. Use version_id or version_stage for a specific version and region for a regional override.

## Ruby and Rack startup

Run this before constructing application clients, for example at the top of config.ru.

```ruby
require "aws_secrets_manager"

AwsSecretsManager.configure do |config|
  config.region = ENV.fetch("AWS_REGION")
  config.client_options = { http_open_timeout: 2, http_read_timeout: 5, retry_limit: 2 }
  config.secret "prod/db", type: :key_value, prefix: "DB_",
    only: %w[host port userName], mapping: { "userName" => "user" }
  config.secret "prod/token", as: "APP_TOKEN", optional: true
end

AwsSecretsManager.validate!
AwsSecretsManager.load!
```

The JSON fields host, port and userName become DB_HOST, DB_PORT and DB_USER. The return value lists written keys. For a single secret use `AwsSecretsManager.load!("prod/token", as: "APP_TOKEN")`. To read configured secrets without changing ENV, call `AwsSecretsManager.fetch_all`. Names must be unique for fetch_all. Selection, mapping, flattening and prefixes apply only to ENV writes.

| Option | Behavior |
| --- | --- |
| config.prefix | Global prefix, overridden by each secret's prefix |
| config.overwrite | Defaults to false. Set true to replace existing values |
| config.on_conflict | Defaults to :raise. Use :skip to retain existing values |
| config.batch | Defaults to false. Groups up to 20 distinct same-region names. Versioned or mixed groups use individual reads |
| config.client | Custom SDK-compatible client for the default region |
| config.client_options | SDK options including endpoint, timeouts and retries |
| config.cache_ttl | Seconds to cache each exact read group in process memory. Zero disables caching |
| config.instrumenter | Callable receiving an event symbol and count, duration in seconds and success keywords |

Use `flatten: true` to expand nested objects. Select dotted paths such as db.host before mapping. Numbers and booleans become strings. Nulls, arrays, embedded null bytes and ambiguous normalized keys raise. Camel case, hyphens, dots and slashes become uppercase underscore-separated keys. Use explicit aliases for paths and ARNs. A duplicate target in the same load always raises.

All values are prepared before writing. The writer serializes gem writes and attempts rollback on failure. Other threads can still observe changes to the process environment. Prefer direct reads when isolation matters.

## Rails

```sh
bin/rails generate aws_secrets_manager:install
# Or supply default values
bin/rails generate aws_secrets_manager:install --region=eu-central-1 --secret=prod/app
```

Set AWS_REGION and AWS_SECRET_NAME for the generated JSON initializer. AWS_SECRETS_ENABLED=false disables it during builds. Tests default to disabled. Use true to enable explicitly. Review the initializer and restrict keys with only before deployment. For configuration read before initializers, load secrets earlier in config/application.rb after requiring the gem. Avoid loading twice.

## YAML

Store definitions in config/secrets_manager.yml. Never put actual values in this file.

```yaml
production:
  region: eu-central-1
  prefix: APP_
  secrets:
    - name: prod/database
      type: key_value
      only: [host, port]
```

```ruby
AwsSecretsManager.configure do |config|
  config.load_yaml("config/secrets_manager.yml", environment: "production")
end
AwsSecretsManager.load!
```

Omit environment for an unwrapped mapping. The loader replaces configured definitions and disallows aliases and Ruby objects.

## Refreshing rotated secrets

`reload!` bypasses the cache and reloads configured secrets. It can replace keys previously written by the loader while their values remain unchanged. Keys missing from later responses stay in ENV. A one-off load does not register a definition.

```ruby
AwsSecretsManager.start_refresh!(interval: 300, on_error: ->(klass) { warn klass.name }) do |keys|
  # Reconnect dependent clients here when needed.
end

# During shutdown
AwsSecretsManager.stop_refresh!
```

Start one worker per process after forking. Stop it before reconfiguration. Hook exceptions terminate the worker. This polls AWS for rotated values. It does not change secrets in AWS or recreate existing connections. Configure at startup. Calling reset! stops the worker, clears configuration, client references and cache, and leaves ENV intact.

## Troubleshooting and migration from 1.x

- Existing get_secret_value(secrets: [...]), aws_region and Config constants remain available. The legacy call retains overwrite behavior. Migrate to config.secret and load! for conflict protection.
- Both symbol and string hashes work. Empty lists, unknown options, invalid JSON and duplicate normalized names now fail. Review path-based keys and use as or mapping for stable names.
- Rescue AwsSecretsManager::Error or specific subclasses such as ValidationError, InvalidSecretFormatError, EnvConflictError, SecretNotFoundError, AccessDeniedError, DecryptionError and FetchError. For SDK configuration errors check region and credentials.
- For a missing secret check the name, region and version. For an access error check the role and key policy. Avoid logging ENV, raw responses or parser input.

See [development and testing](CONTRIBUTING.md), [security reporting](SECURITY.md) and the [MIT license](LICENSE.txt).
