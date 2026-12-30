# Observability and readiness

Pass a callable as `instrumenter`. It receives an event symbol and keyword arguments for count, duration in seconds and success. Events include fetch, batch_fetch, load, reload, conflict, cache_hit, cache_miss, cache_eviction, retry, failover, refresh_error and callback_error. A retry event reflects completed SDK response contexts. The `invalidate` event counts distinct names. A `shared_cache_error` event reports a failed cache operation without the original error or identifier. Inspect `circuit_status` for local regional state.

```ruby
manager.config.instrumenter = lambda do |event, count:, duration:, success:|
  logger.info([event, count, duration.round(4), success].join(" "))
end
```

Use `AwsSecretsManager::Adapters.opentelemetry(trace)`, `.prometheus(histogram)`, `.datadog(statsd)` or `.sentry(Sentry)` with application-owned clients. Rails forwards events to ActiveSupport using names such as `fetch.aws_secrets_manager`. Keep metric labels limited to event and success.

Health reports the last configured ENV load without network access. A skipped conflict or refresh error degrades status. Identical existing values do not count as conflicts. Check `skipped_conflicts` alongside `loaded_secrets`, which counts fetched definitions. Read-only managers should use application-specific readiness.

Mount `use AwsSecretsManager::Readiness, manager: manager, path: "/ready"` in Rack. Responses contain only the status. A healthy load returns HTTP 200. Degraded and unloaded states return 503. A successful load cannot predict future AWS availability.
