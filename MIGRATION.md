# Migrating to 2.4

## From 2.3

- Existing synchronous reads and process-local caching keep their defaults. Async pools start on first submission. Call `close` at shutdown.
- A configured circuit now allows one probe after cooldown. Handle transient errors during recovery or configure an approved replica.
- Invalidating an identifier supersedes outstanding ENV loads for the same source on this manager. Handle `StaleLoadError` by starting a fresh load when appropriate.
- Shared caching is optional. Supply an explicit region, a private namespace and an authenticated encryptor. Review [cache restrictions](CACHING.md#shared-cache) before enabling it.
- Rails cache preloading is opt-in. Use it only when the boot environment can access all required secrets.

## From 1.x

1. Upgrade Ruby to 3.3 or later. Use a supported SDK from the 1.x series starting at 1.108.
2. Keep the old initializer for comparison. The legacy get_secret_value method still overwrites unprotected keys. Register each definition once through config.secret, then use load! to enable conflict checks.
3. Set a stable prefix or map names explicitly. For example, db.host and db-host normalize to the same target. Select JSON fields with only before mapping. Set as for single values.
4. Run validate! offline, then run plan against your staging account. Review all five groups of key names, especially conflicts and removals. Plans perform reads and can populate the cache.
5. Load before constructing database clients. Reconnect clients on changed keys. Test rotation with a dedicated secret before rollout.

## From 2.0

- Pass a name when using one-off load options. Calls like load!(as: "TOKEN") now raise.
- The default protected set now covers more SDK, linker, Bundler and RubyGems settings. Rename targets before deploying. The list is available at config.protected_keys.
- JSON and binary input limits, cache wait timeouts and explicit version checks can reject previously accepted inputs. See the [configuration table](GUIDE.md#ruby-and-rack-startup).
- Telemetry subscribers now receive several event names. Filter by event before aggregating durations. A load can include both fetch and batch_fetch events.
- The cache uses LRU. Stale reads are disabled unless stale_if_error is positive. Only current configured projections can remove missing fields. Changing mapping, selection or prefix leaves old keys untouched.
- Configuration arrays and hashes are immutable. Replace collections via setters or load_yaml. After changing credentials or clients, review conflicts. Prefer an independent Manager per credential boundary.

## Rollback

Keep the previous Gemfile.lock, configuration and container image. Stop workers and restart the previous build if checks fail. reset! alone does not undo ENV writes. If a new AWS version was published, coordinate any rollback of the credential separately.
