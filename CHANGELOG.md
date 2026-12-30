## [Unreleased]

## [2.4.0] - 2026-12-30

- Submit single or grouped reads with `fetch_async` and `fetch_all_async`. Futures support bounded waits, propagate errors and reject results from obsolete configurations.
- After a regional circuit cooldown, admit one recovery probe. Inspect the local state with `circuit_status` or reset it with `reset_circuit!`.
- Opt into encrypted shared caching through Redis or a Rails cache store. Local caching remains the default when a TTL is configured.
- Evict groups with `invalidate_many!` or check AWSCURRENT with `invalidate_if_changed!`. Invalidating a name also prevents an older pending load on that manager from overwriting ENV.
- Warm the cache at Rails boot with `config.aws_secrets_manager.preload` and use the new preload, invalidate and circuit tasks.

Ruby 3.3 or newer is required. Existing applications can keep their current read and cache settings. See the [upgrade guide](https://www.alekpopovic.com/aws-secrets-manager/migration.html) and [shared cache setup](https://www.alekpopovic.com/aws-secrets-manager/caching.html#shared-cache).

## [2.3.0] - 2026-12-30

- Separate the AWS lookup path from ENV aliases and protect rotation ownership on direct client changes.
- Validate candidate configurations, reject duplicate keys, bound YAML input and detect known ENV collisions offline.
- Add schema conversions, partial reads, cache-only workers, configurable byte limits and cache diagnostics.
- Support optional role providers, regional read policies, deadlines, metadata and change notifications.
- Improve health reporting, Rack readiness, Rails reload handling and CLI automation.
- Expand CI to cover real framework examples, generated cache and ENV tests, package checks and API documentation.

- Add CLI commands for configuration checks, diagnostics, previews and process startup, plus Rails tasks.
- Add optional OpenTelemetry, Datadog, Prometheus and Sentry adapters.
- Document migration, architecture, performance, troubleshooting and nine deployment examples.
- Expand type checks, mutation tests, SDK compatibility checks and release verification.
- Keep client lookup failures visible when a nested JSON field has a default.

## [2.2.0] - 2026-12-30

- Add typed fields, defaults, nested paths, preview, health, input bounds and operation events.
- Expand reserved names to protect runtime and cloud configuration.

## [2.1.0] - 2026-12-30

- Isolate locks, bound waits, group concurrent batches, add LRU, per-secret TTL and optional stale reads.

## [2.0.1] - 2026-12-30

- Preserve rotation after reconfiguration and restrict missing-field cleanup to matching projections.
- Reject ignored arguments and invalid configuration. Measure the actual read outcome inside rescue blocks.

## [2.0.0] - 2026-12-18

### Migration

- Require Ruby 3.3 or newer. Keep the 1.x loader for migration. Protected ENV names now apply to all writes.
- Use configuration methods instead of mutating definition arrays. Existing values are preserved by default in load!.
- Review normalized names, conflict rules and the Rails initializer before upgrading.

### Changes

- Add independent manager instances, bounded caching, invalidation, shared cache misses and grouped regional reads.
- Guard concurrent writes against stale results. Filter object inspection and telemetry, and expose worker lifecycle controls.
- Support metadata checks, JSON field reads, Rails diagnostics, notifications and post-fork client rebuilding.
- Package RBS declarations and test installation, Rails boot and LocalStack in CI.

- Add direct reads, guarded ENV loading, safe YAML definitions, Rails generation and opt-in refresh.
- Add versioned, binary, regional, cached and batch reads.
- Validate every definition and stage writes before changing ENV.
- Keep legacy loading with stricter validation and normalized paths. See README.md for migration.
- Reduce runtime dependencies to the AWS Secrets Manager SDK.


## [0.1.0] - 2024-08-29

- Initial release
