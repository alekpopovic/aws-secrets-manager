# Rotation and process lifecycle

Use `manager.rotation_status("db")` for the rotation schedule, `manager.versions("db")` for history and `manager.changed?("db", version_id: checkpoint)` to compare the caller's checkpoint with AWSCURRENT. A missing current label raises SecretNotFoundError.

## Version checkpoints

Use a saved version ID for a current-stage secret. Checking metadata requires `DescribeSecret`.

```ruby
next_version = manager.invalidate_if_changed!("app/db", version_id: checkpoint)
if next_version
  manager.preload!
  checkpoint = next_version
end
```

An unchanged version returns nil. A change evicts all cached variants of the logical name and returns the current version ID. Save the checkpoint only after downstream work succeeds. No label raises `SecretNotFoundError`. Use a separate checkpoint for each region. The metadata read and subsequent value read are separate requests.

`invalidate_many!(["app/db", "app/token"])` validates all identifiers first, then evicts each distinct logical name. A shared store failure can leave partial invalidation. Retry the entire group on `FetchError`. Invalidating an in-flight ENV load on the same manager makes that load fail with `StaleLoadError`. Other processes must reload their own ENV.

## Cache-only applications

Use a poll interval below the shortest effective TTL, allowing for jitter and network delays.

```ruby
manager.preload!
manager.start_refresh!(interval: 30, cache_only: true, on_error: ->(klass) { warn klass.name })
```

The worker refreshes configured reads without clearing fresh values first. It never exports values in this mode. `preload!(force: true)` performs a single forced fill.

## ENV applications

Register a definition with `on_change: ->(keys) { changes << keys }` where changes is an application queue. The callback runs after commit and receives changed ENV names only. Avoid reconnecting from the worker during active requests. Drain work before replacing a connection pool. See [ActiveRecord](examples/rails/rotation.rb) and its [connection API](https://api.rubyonrails.org/classes/ActiveRecord/ConnectionHandling.html).

Start one worker per process. Call `after_fork!` in the child and recreate any injected client. A manually stopped worker stays stopped. Use `restart_refresh!` to resume with previous settings or `close` to reset all manager resources. An optional waiter receives a condition, mutex and delay. It must release the mutex while waiting.

For Rails reload hooks set `config.aws_secrets_manager.refresh = { interval: 60, on_error: ->(klass) { warn klass.name } }` after arranging configuration at boot. The integration stops before class unload and starts during preparation. Avoid a second manual worker.
