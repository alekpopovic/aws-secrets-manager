# Roadmap

## Implemented on main

- 2.0.1 fixes rotation ownership, missing-field behavior, validation and event status.
- 2.1 adds isolated synchronization, per-secret LRU caching, bounded waiting and parallel batch processing.
- 2.2 adds typed reads, nested paths, policy checks, plans, health and expanded events.
- 2.3 includes CLI commands, Rails tasks, observability adapters and deployment examples.
- [2.4.0](https://github.com/alekpopovic/aws-secrets-manager/releases/tag/v2.4.0) adds async reads, single-probe circuit recovery, encrypted Redis and Rails caches, version-aware invalidation and Rails boot preloading.

The 2.3 source also includes strict input parsing, bounded caches by payload bytes, regional failover, role providers, optional cache warming, schema validation, CLI diagnostics, Rack readiness, Rails reload integration and reproducible package checks.

## Version 2.4.0 on 2026-12-30

Install 2.4.0 from [RubyGems](https://rubygems.org/gems/aws-secrets-manager/versions/2.4.0) or [GitHub Packages](https://github.com/users/alekpopovic/packages/rubygems/aws-secrets-manager/1875952585). The [GitHub Release](https://github.com/alekpopovic/aws-secrets-manager/releases/tag/v2.4.0) includes the gem, its SHA-256 checksum and an SPDX inventory. See the [upgrade guide](MIGRATION.md#from-23) for changes since 2.3.

The [release workflow](https://github.com/alekpopovic/aws-secrets-manager/actions/runs/52852727899) built commit `b2ac535` and generated a build attestation. All 208 examples passed on Ruby 3.3, 3.4 and 4.0 with 99.67% line coverage and 98.94% branch coverage. The RubyGems download matched the GitHub Release checksum. A clean installation passed CLI validation and synchronous and asynchronous reads with a stubbed AWS client.

## Version 2.3.0 and earlier releases

[Version 2.3.0](https://rubygems.org/gems/aws-secrets-manager/versions/2.3.0) was built from `02a0ee0`. The [Ruby matrix and quality checks](https://github.com/alekpopovic/aws-secrets-manager/actions/runs/52778942463) passed. The local suite had 189 examples, 99.62% line coverage and 98.96% branch coverage.

The [publication run](https://github.com/alekpopovic/aws-secrets-manager/actions/runs/52779021764) added ten versions from [pinned revisions](https://github.com/alekpopovic/aws-secrets-manager/blob/a480a5a/releases/SOURCES). Downloads of all 19 versions matched their SHA-256 checksums. An isolated installation of the downloaded 2.3.0 gem passed CLI version, configuration validation and a stubbed SDK read.

### 1. Follow-up review

- [x] Reviewed [migration guidance](MIGRATION.md) for stricter input validation, ENV naming and refresh behavior.
- [x] Confirmed the historical Gitleaks finding in the README at `3bec3c5` was a synthetic example. The exception covers only that fingerprint.
- [x] Ran the full coverage gate, offline examples and LocalStack. The follow-up suite passed 191 examples with 99.62% line coverage and 98.96% branch coverage.
- [x] Reviewed the four surviving mutations and added regression cases for concurrent regional fills and blank version labels. See [mutation analysis](CONTRIBUTING.md#mutation-analysis).

### 2. Complete optional integration checks

- [x] Verified a live read in a dedicated AWS test account. The returned plaintext matched the synthetic fixture. Confirmed scheduled deletion with a seven-day recovery window.
- [ ] Exercise the [Hanami provider](examples/hanami/secrets.rb) in a sample app. Verify registration, read-only access and shutdown.
- [ ] Exercise [ActiveRecord rotation](examples/rails/rotation.rb) with a disposable PostgreSQL database. Drain active work, rotate credentials, reconnect, verify a query and test rollback.
- [ ] Run the [Kubernetes Job](examples/kubernetes/job.yaml) in an isolated namespace with a real test image and scoped workload identity. CI already validates the manifest and runs the Docker image locally.
- [ ] Review the first weekly 600-second stress run and compare the scale results with [the benchmark baseline](BENCHMARKS.md). Track both latency and heap growth.

### 3. GitHub release history

[GitHub Releases](https://github.com/alekpopovic/aws-secrets-manager/releases) and [GitHub Packages](https://github.com/alekpopovic/aws-secrets-manager/packages) cover all 19 versions through [2.3.0](https://github.com/alekpopovic/aws-secrets-manager/releases/tag/2.3.0). The [package workflow](https://github.com/alekpopovic/aws-secrets-manager/actions/runs/52780436262) added eight missing versions. Each release includes the RubyGems archive and its SHA-256 file. See [tag revisions](releases/TAGS) and [all checksums](releases/ALL_SHA256SUMS).

Historical tags include both numeric and v-prefixed names. Keep these tags intact. Use the standard release workflow for future versions. The historical uploads have no new build attestations or SPDX inventories.

- [x] Verified the [published API documentation](https://www.alekpopovic.com/aws-secrets-manager/api/).

### RubyGems trusted publishing

The [manual OIDC check](https://github.com/alekpopovic/aws-secrets-manager/actions/runs/52848992661) found no matching publisher. Version 2.4.0 used the existing release token. Keep the fallback until a trusted release succeeds.

- [ ] Register the RubyGems Trusted Publisher for `alekpopovic/aws-secrets-manager` and `gem-push.yml`.
- [ ] Dispatch the Release workflow manually from main to check trust without publishing.
- [ ] On a later release, verify that the trusted credentials step published the gem and the registry checksum matched. Remove the fallback only after that succeeds.

## Scope

Keep runtime dependencies limited to the Secrets Manager SDK. The production API reads secrets and manages local state. Automated fixture creation and deletion are restricted to the loopback LocalStack test. The optional live integration script only reads an explicitly supplied ARN.
