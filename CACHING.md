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

## Shared cache

Version 2.4 provides adapters for Redis and ActiveSupport cache stores. Choose one when processes with the same AWS access policy need to share results. Local caching remains the default. The shared backend replaces the local value cache. A cache hit can return data without an AWS authorization check until expiry or invalidation. Use a dedicated namespace and encryption key for each environment, tenant and credential boundary.

The following example assumes Rails, a shared Rails cache store and a separately provisioned 32-byte random key encoded as Base64. Keep that key outside the store and outside the secrets being fetched. For a standalone Redis application, add the `redis` and `activesupport` gems and supply a configured Redis client.

For Rails 7.2 and 8.0, use `gem "json", "~> 2.0"` in the application Gemfile if ActiveSupport passes the removed `quirks_mode` option to JSON 3. This incompatibility can cause repeated `shared_cache_error` events and AWS reads. The test matrix covers these Rails lines with JSON 2 and Rails 8.1 with JSON 3.

```ruby
require "aws_secrets_manager"
require "active_support"
require "active_support/core_ext/time"
require "active_support/message_encryptor"

key = ENV.fetch("ASM_CACHE_KEY_BASE64").unpack1("m0")
raise "Expected a 32-byte key" unless key.bytesize == 32
encryptor = ActiveSupport::MessageEncryptor.new(key, cipher: "aes-256-gcm", serializer: :json)
cache = AwsSecretsManager::SharedCache.rails(Rails.cache,
  namespace: "billing-production-reader", encryptor: encryptor)
# For a Redis client, use AwsSecretsManager::SharedCache.redis(redis, namespace: ..., encryptor: ...)
store = AwsSecretsManager::Manager.new(region: "eu-west-1", cache_ttl: 60,
  shared_cache: cache, env_enabled: false)
```

The encryptor must support authenticated `encrypt_and_sign` and `decrypt_and_verify` with purpose binding and expiry. Each value is bound to a cache address derived from the namespace, generations, logical source, region, version, type and read policy. Binary values are encoded before encryption. Treat the backend as trusted infrastructure. Restrict access, protect the connection, set backend timeouts and avoid logging cache data. The application owns the store connection.

- Only positive results with a positive TTL are stored. Backend TTLs and encrypted expiry apply. Generation markers expire after one day, which can cause an earlier miss. TTL jitter may shorten entries.
- A store read, decryption or entry write failure emits `shared_cache_error`. Misses use AWS. Explicit invalidation failures raise `FetchError`. The SDK operation timeout does not bound external store calls.
- `invalidate!(name)` rotates the name generation. `clear_cache!` rotates the namespace generation. Other namespaces are untouched. Old ciphertext expires under its original TTL. Forced preloads invalidate the requested names before reading.
- Cache inspection and memory counters describe local entries only. Use hit and miss events for the shared store. The local size limit does not control remote storage. Shared mode rejects negative caching, stale fallback, byte budgets and local coalescing. Concurrent misses can issue separate AWS requests.
- Replacing the client, SDK options or regional credentials detaches the adapter. Configure credentials first and explicitly select a matching adapter afterward. After a fork, reopen external connections as required by your client.
