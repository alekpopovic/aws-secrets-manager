# Performance checks

Run all commands from the repository root after bundle install.

| Command | What it measures |
| --- | --- |
| bundle exec ruby -Ilib benchmark/reads.rb | Throughput of warmed reads versus SDK stubs |
| bundle exec ruby -Ilib benchmark/regression.rb | Relative latency and expected SDK request count on one machine |
| bundle exec ruby -Ilib integration/stress.rb | 32 threads, 3,200 reads, 200 distinct keys, weak references and refresh lifecycle |
| ASM_SOAK_SECONDS=600 bundle exec ruby -Ilib integration/stress.rb | Longer polling run |
| examples/localstack/run.sh | Disposable local HTTP integration |

The benchmark uses stub responses and excludes network latency. Compare runs on the same host and Ruby version. The weak-reference check covers retained evicted payloads. It cannot rule out all memory leaks.

## Tuning

Start with concurrency 1 and caching disabled. Enable batching for compatible reads within each region. Increase concurrency gradually while observing throttling. SDK retry settings and socket timeouts are separate from the cache wait deadline.

With cache_ttl enabled, a single manager can share a cold fetch between callers. A definition can override the TTL. Cache capacity counts entries, including different versions. Start with the default 128, inspect cache_hits, cache_misses and cache_evictions, and adjust the limit to the working set. A configuration revision discards previous entries. Explicit reload! invalidates all cached values first, so it cannot fall back to old cache data.
