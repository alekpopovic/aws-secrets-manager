# Cache policies and concurrency

Caching is disabled by default. Start with a positive `cache_ttl` in seconds. A definition may supply a different TTL. Each manager keeps an LRU with up to 128 entries by default. Independent names, types, versions, regions and optional policies can occupy distinct entries.

| Option | Default | Effect |
| --- | --- | --- |
| cache_size | 128 | Maximum entry count |
| cache_max_bytes | nil | Limit retained string bytes in parsed responses, including names and JSON keys. Ruby container overhead is additional |
| cache_wait_timeout | 30 | Maximum wait for a competing read |
| negative_cache_ttl | 0 | Cache optional missing reads only. Required reads remain independent |
| ttl_jitter | 0 | Shorten lifetimes by a random fraction up to this value, at most 0.5 |
| stale_if_error | 0 | Allow one stale missed item for a limited time after a transient failure |
| coalesce | false | Share simultaneous identical zero-TTL reads without retaining results |
| concurrency | 1 | Worker count from 1 through 32 |
| reuse_workers | false | Retain workers across parallel read groups. Call close at shutdown |
| batch | false | Group compatible versionless reads in batches up to 20 |

`cache_info(name)` lists fresh variants with remaining seconds, estimated local expiry, payload bytes, region, type and negative status. `cached?(name)` includes negative entries. `stats` includes entries held for stale fallback. `invalidate!(name)` detaches in-flight fills and evicts variants. Configuration changes invalidate previous revisions. A denied request cannot use stale fallback. `reload!` explicitly clears all entries.

For deterministic tests supply a monotonic `clock` returning seconds and `random` returning a fraction from 0 to 1. Wait deadlines always use the system monotonic clock. See [measurements](BENCHMARKS.md) and [rotation](ROTATION.md).
