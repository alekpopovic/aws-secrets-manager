# Architecture

The module and Manager expose the same read and load methods. Each owns configuration, an SDK client factory, a bounded cache and an optional polling thread. The default module is process-wide.

```mermaid
flowchart TD
  Input[Caller or YAML] --> Validator
  Validator --> Reader[Read definitions]
  Reader --> Cache
  Cache -->|miss| Groups[Regional batches and single requests]
  Groups --> SDK[Client factory and SDK]
  SDK --> Parser[Size, encoding and JSON checks]
  Parser --> Values[Typed values]
  Cache -->|hit| Values
  Values -->|fetch| Caller
  Values -->|load or plan| Writer[Select, map and normalize]
  Writer --> Conflicts[Compare keys, ownership and ENV]
  Conflicts -->|plan| Preview[Key names]
  Conflicts -->|load| ENV
```

## Concurrency and failure boundaries

Configuration snapshots carry a revision. A writer records a token per region and secret name before I/O. A later load for the same source or a changed revision prevents the older operation from committing. Unrelated reads can proceed in parallel. Waiters for the same cached key have a deadline. No network call holds the ENV monitor.

Writes from this gem share one process-wide monitor. Updates are staged and the writer attempts rollback on failure. Other code can observe or change ENV outside this monitor. An unchanged value is only eligible for managed rotation when the recorded source and key match. Removal additionally requires the same configured projection and an unchanged value.

## Shared reads and asynchronous work

Async jobs capture a configuration revision and check it before and after reading. Their executor is separate from batch workers. Shared caching replaces the local value cache for the selected manager. It uses a namespace generation and a per-name generation. In-flight responses are stored under the generations observed before the SDK call, so an invalidated fill cannot restore a reachable entry. Cache network operations run outside the manager monitor.

## Sensitive data

Raw SDK results and returned hashes contain secrets. Internal inspectors redact state. Events contain only duration, count and success. Names in plans and lists may still reveal infrastructure details. A CLI exec replaces its own process and passes arguments directly, without shell interpolation.
