# Application guide

## Installation

Version 2 requires Ruby 3.3 or later. Add the gem to your Gemfile and commit your application’s lockfile.

```ruby
gem "aws-secrets-manager", "~> 2.0"
```

Run `bundle install`. CI exercises Ruby 3.3, 3.4 and 4.0 with Rails 7.2, 8.0 and 8.1 respectively. The only runtime gem dependency is the Secrets Manager SDK. The examples follow the main branch. Check the [changelog](CHANGELOG.md) for your installed version.

| Ruby | Rails | Secrets Manager SDK in CI |
| --- | --- | --- |
| 3.3 | 7.2 | 1.108.0 |
| 3.4 | 8.0 | 1.130.x |
| 4.0 | 8.1 | Latest compatible 1.x |

The SDK version in the first row is the lower bound of the runtime dependency.

## Authentication

Use the SDK credential provider chain, preferably a workload role. Set AWS_REGION or configure a region in Ruby. Grant [GetSecretValue](https://docs.aws.amazon.com/secretsmanager/latest/apireference/API_GetSecretValue.html) on each required secret. Batch reads also require [BatchGetSecretValue](https://docs.aws.amazon.com/secretsmanager/latest/apireference/API_BatchGetSecretValue.html). Customer-managed encryption keys require kms:Decrypt. Keep credentials and secret values out of source control and logs.

Minimal single-secret policy example for reads and metadata checks. Replace the example ARN with the exact ARN from your account. Remove DescribeSecret if metadata checks are unused.

```json
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Action": ["secretsmanager:GetSecretValue", "secretsmanager:DescribeSecret"],
    "Resource": "arn:aws:secretsmanager:eu-west-1:123456789012:secret:prod/db-AbCd12"
  }]
}
```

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

### Separate clients and metadata

```ruby
production = AwsSecretsManager::Manager.new(region: "eu-west-1", cache_ttl: 60)
host = production.fetch_key("prod/database", "host")
port = production.fetch_key("prod/database", "port", cast: :integer, default: 5432)
enabled = production.dig("prod/config", "features", 0, "enabled", cast: :boolean)
metadata = production.describe("prod/database")
available = production.exists?("prod/database")
production.invalidate!("prod/database")
production.clear_cache!
```

Supported casts are :integer, :float, :string, :boolean, :json and :array. A default is returned unchanged for a missing key, out-of-range array index or missing optional secret. JSON null and false are present values. Authorization, transport and conversion errors propagate.

Each manager has a separate configuration, SDK client pool, cache and refresher. All managers share the process ENV. Use full ARNs for cross-account reads and configure the target region. Use an independent manager per credential provider. Metadata queries need [DescribeSecret](https://docs.aws.amazon.com/secretsmanager/latest/apireference/API_DescribeSecret.html). Only a missing resource returns false from exists?. Other errors propagate. A missing JSON field raises SecretNotFoundError.

## Asynchronous reads

Use a future when the application has other work to do while a request is in flight. This example runs with SDK stubs.

```ruby
require "aws_secrets_manager"

store = AwsSecretsManager::Manager.new(region: "eu-west-1", concurrency: 2,
  client_options: { stub_responses: true })
begin
  store.client.stub_responses(:get_secret_value, secret_string: "fixture")
  store.config.secret("app/db")
  one = store.fetch_async("app/token")
  group = store.fetch_all_async
  raise "Unexpected value" unless one.value(timeout: 3) == "fixture"
  raise "Unexpected names" unless group.value.keys == ["app/db"]
ensure
  store.close
end
```

`fetch_async` accepts the same options as `fetch`. Pass an explicit definition array to `fetch_all_async` or use the manager's configured definitions. Both calls capture their inputs at submission. Validation can raise immediately. The future returns the original result or raises the read error when you call `value`. Treat the result as sensitive. Repeated waits on the same future return the same object.

`ready?` covers success and failure. A wait timeout raises `FetchError` and leaves the job running. Configure `operation_timeout` and SDK timeouts separately. Each manager starts a dedicated pool lazily, with `concurrency` workers and up to 64 waiting jobs. Submitting to a full queue raises `FetchError`. A group can also use up to `concurrency` parallel SDK workers. Use `reuse_workers: true` to share the group worker pool. Avoid waiting on dependent jobs from worker callbacks.

An outstanding read that observes a configuration change raises `StaleLoadError`. Finish reads before changing configuration. Close managers during shutdown. Call `after_fork!` in the child and submit new jobs there. Futures belong to the originating process.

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
| config.region | SDK region, optionally overridden per secret |
| config.secret_prefix | AWS path prepended to relative names. Full ARNs pass through unchanged |
| config.strict | Require an ENV prefix and JSON allowlist before loading. Defaults to false |
| config.require_prefix | Require a nonblank ENV prefix independently of strict mode |
| config.require_allowlist | Require a nonempty only list when exporting JSON |
| config.max_secret_size | Maximum response bytes, default 65,536 |
| config.max_json_depth | Maximum JSON nesting, default 100 |
| config.max_env_keys | Maximum staged keys, default 1,000 |
| config.cache_wait_timeout | Seconds to wait for an overlapping cache fill, default 30 |
| config.stale_if_error | Grace period in seconds, default 0. Applies to a single cache miss on network, throttling or internal service errors. Explicit reload clears cached data |
| config.prefix | Global prefix, overridden by each secret's prefix |
| config.overwrite | Defaults to false. Set true to replace existing values |
| config.on_conflict | Defaults to :raise. Use :skip to retain existing values |
| config.batch | Defaults to false. Groups up to 20 distinct same-region names. Regions are grouped separately. Versioned entries use individual reads |
| config.client | Custom SDK-compatible client for the default region |
| config.client_options | SDK options including endpoint, timeouts and retries |
| config.cache_ttl | Seconds to cache each versioned read in process memory. Each definition can override the TTL. Zero disables caching |
| config.cache_size | Maximum cached entries, default 128. Concurrent misses share reads when TTL is enabled |
| config.concurrency | Shared worker limit for batch and individual reads, 1 to 32. Defaults to 1 |
| config.protected_keys | Reserved ENV targets even with overwrite enabled. Defaults include PATH, HOME, RUBYOPT, RUBYLIB, LD_PRELOAD and AWS credential keys |
| config.on_missing | :keep by default. Use :raise or :remove for missing fields from previously loaded configured secrets |
| config.instrumentation_error | Optional callable receiving the exception class when telemetry fails |
| config.instrumenter | Callable receiving an event symbol and count, duration in seconds and success keywords |

Use `flatten: true` to expand nested objects. Select dotted paths such as db.host before mapping. Numbers and booleans become strings. Nulls, arrays, embedded null bytes and ambiguous normalized keys raise. Camel case, hyphens, dots and slashes become uppercase underscore-separated keys. Use explicit aliases for paths and ARNs. A duplicate target in the same load always raises.

All values are prepared before writing. The writer serializes gem writes and attempts rollback on failure. Other threads can still observe changes to the process environment. Prefer direct reads when isolation matters.

## CLI and diagnostics

```sh
aws-secrets-manager version
aws-secrets-manager validate -c config/secrets_manager.yml -e production
aws-secrets-manager list -e production
aws-secrets-manager doctor -e production
aws-secrets-manager plan -e production
aws-secrets-manager exec -e production -- bundle exec puma
```

The default file is config/secrets_manager.yml. Omit -e for a flat document. List prints identifiers and types. Doctor checks metadata. Plan reads AWS and prints only key names grouped by create, update, skip, conflicts and remove. Invalid or protected targets raise. Exec replaces the CLI process with the specified executable. Use a trusted configuration and restrict the fields inherited by child processes.

`AwsSecretsManager.plan` leaves ENV untouched. `AwsSecretsManager.health` reports local state without network calls. Neither result contains secret values. A healthy status indicates a recorded load, not a live availability probe.

## Monitoring

The instrumenter receives fetch, batch_fetch, load, reload, conflict, cache_hit, cache_miss, cache_eviction, retry and refresh_error events. Fetch describes a group of uncached reads. Retry counts come from completed SDK response contexts. Use duration for timed operations and count for counters. Adapter clients are supplied by the application.

```ruby
# Choose one adapter after configuring its library.
config.instrumenter = AwsSecretsManager::Adapters.opentelemetry(OpenTelemetry::Trace)
# config.instrumenter = AwsSecretsManager::Adapters.prometheus(histogram)
# config.instrumenter = AwsSecretsManager::Adapters.datadog(statsd)
# config.instrumenter = AwsSecretsManager::Adapters.sentry(Sentry)
```

Prometheus histograms need event and success labels. The OpenTelemetry adapter records events on the current span. Rails emits ActiveSupport notifications when a custom instrumenter is absent.

## Examples

[Plain Ruby](examples/ruby/read.rb) · [Rails](examples/rails/aws_secrets_manager.rb) · [Rack](examples/rack/config.ru) · [Sinatra](examples/sinatra/app.rb) · [Sidekiq](examples/sidekiq/server.rb) · [Puma](examples/puma/puma.rb) · [Docker](examples/docker/Dockerfile) · [Kubernetes](examples/kubernetes/job.yaml) · [LocalStack](examples/localstack/run.sh)

Replace the placeholder image and service account in the Kubernetes example. Build the CLI container from the repository root. LocalStack requires Docker and uses dummy credentials.

## Rails

```sh
bin/rails generate aws_secrets_manager:install
# Or supply default values
bin/rails generate aws_secrets_manager:install --region=eu-central-1 --secret=prod/app
```

Set AWS_REGION and AWS_SECRET_NAME for the generated JSON initializer. AWS_SECRETS_ENABLED=false disables it during builds. Tests default to disabled. Use true to enable explicitly. Review the initializer and restrict keys with only before deployment. For configuration read before initializers, load secrets earlier in config/application.rb after requiring the gem. Avoid loading twice.

For YAML generation use `bin/rails g aws_secrets_manager:install --yaml --secret=prod/db --prefix=APP_ --cache-ttl=60`. Provide a secret name or edit the generated placeholder before boot.

Rails application configuration accepts `config.aws_secrets_manager.region`, `cache_ttl` and other manager options. The generated initializer uses the Rails enabled setting unless AWS_SECRETS_ENABLED overrides it. By default it runs outside test. Explicit initializer options take precedence over application configuration. Subscribe to `fetch.aws_secrets_manager` for counts, duration and success flags.

Run `bin/rails aws_secrets_manager:validate`, `list` or `doctor` to check configuration, list identifiers or check metadata access. Use `plan` and `health` for export and local diagnostics. Invoking these tasks boots the application and runs its initializers. Treat identifiers as private.

### Warm the Rails cache

```ruby
# config/application.rb
config.aws_secrets_manager.config_for = :asm
config.aws_secrets_manager.cache_ttl = 60
config.aws_secrets_manager.preload = true
```

Define the secrets in the current environment of `config/asm.yml`. The opt-in initializer calls `preload!` after configuration initializers, without exporting to ENV. A failed read stops boot. Leave preloading off for builds and tests without credentials. A zero TTL performs a read without retaining the value.

```sh
bin/rails aws_secrets_manager:preload
bin/rails 'aws_secrets_manager:invalidate[app/db]'
bin/rails aws_secrets_manager:circuit
```

Tasks boot the application. The circuit state and local cache belong to the task process. For cross-process warming and eviction, use the same [shared cache](CACHING.md#shared-cache) as your application. Use synthetic names in examples and keep sensitive identifiers out of shell history.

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

`reload!` bypasses the cache and reloads configured secrets. It can replace keys previously written by the loader while their values remain unchanged. With on_missing set to :remove, only unchanged managed values from the same region and secret can be removed. The default retains missing keys. A one-off load does not register a definition.

```ruby
AwsSecretsManager.start_refresh!(interval: 300, on_error: ->(klass) { warn klass.name }) do |keys|
  # Reconnect dependent clients here when needed.
end

# During shutdown
AwsSecretsManager.stop_refresh!
```

Start one worker per process after forking. Stop it before reconfiguration. Only changed keys trigger callbacks. Hook failures are isolated. Failures increase the delay up to 16 times the interval before jitter. Use jitter: 0 to disable the default 10% jitter. This polls AWS for rotated values. It does not change secrets in AWS or recreate existing connections. Configure at startup. Calling reset! stops the worker, clears configuration, client references and cache, and leaves ENV intact.

Inspect `stats` for cache hits, misses, request counts and worker state. Use `refresh_running?`, `last_refresh_at`, `last_refresh_error` and `restart_refresh!` for lifecycle management. The last error is a class, never the original exception.

For Puma with preloading, call `AwsSecretsManager.after_fork!` inside `before_worker_boot` on Puma 8. This clears inherited SDK clients and cache and resumes a previously running worker. Recreate injected clients in the child. For Sidekiq, start polling inside the server startup hook and call `stop_refresh!` on shutdown.

## Troubleshooting and migration from 1.x

- Upgrade to Ruby 3.3 or later. Run validate! and check your normalized keys before enabling writes. The generated Rails initializer now expects one JSON secret by default.
- Configuration collections are immutable. Use config.secret or load_yaml instead of mutating config.secrets. Repeated identical definitions are ignored. Prefer a configure block for related changes.
- A competing load of the same source or a configuration change can raise StaleLoadError. Retry using the current configuration if needed. Overlapping loads of independent names can complete separately.
- The protected_keys list also applies to legacy writes. Prefer aliases and prefixes to relaxing these protections.

- Existing get_secret_value(secrets: [...]), aws_region and Config constants remain available. The legacy call retains overwrite behavior. Migrate to config.secret and load! for conflict protection.
- Both symbol and string hashes work. Empty lists, unknown options, invalid JSON and duplicate normalized names now fail. Review path-based keys and use as or mapping for stable names.
- Rescue AwsSecretsManager::Error or specific subclasses such as ValidationError, InvalidSecretFormatError, EnvConflictError, SecretNotFoundError, AccessDeniedError, DecryptionError and FetchError. For SDK configuration errors check region and credentials.
- For a missing secret check the name, region and version. For an access error check the role and key policy. Avoid logging ENV, raw responses or parser input.

See [development and testing](CONTRIBUTING.md), [security reporting](SECURITY.md) and the [MIT license](LICENSE.txt).
