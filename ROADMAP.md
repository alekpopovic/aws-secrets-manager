# Roadmap

## Implemented on main

- 2.0.1 fixes rotation ownership, missing-field behavior, validation and event status.
- 2.1 adds isolated synchronization, per-secret LRU caching, bounded waiting and parallel batch processing.
- 2.2 adds typed reads, nested paths, policy checks, plans, health and expanded events.
- 2.3 includes CLI commands, Rails tasks, observability adapters and deployment examples.

The 2.3 source also includes strict input parsing, bounded caches by payload bytes, regional failover, role providers, optional cache warming, schema validation, CLI diagnostics, Rack readiness, Rails reload integration and reproducible package checks.

Milestones describe source changes. Check RubyGems for published versions.

## RubyGems release on 2026-12-30

[Version 2.3.0](https://rubygems.org/gems/aws-secrets-manager/versions/2.3.0) was built from `02a0ee0`. The [Ruby matrix and quality checks](https://github.com/alekpopovic/aws-secrets-manager/actions/runs/52778942463) passed. The local suite had 189 examples, 99.62% line coverage and 98.96% branch coverage.

The [publication run](https://github.com/alekpopovic/aws-secrets-manager/actions/runs/52779021764) added ten versions from [pinned revisions](https://github.com/alekpopovic/aws-secrets-manager/blob/a480a5a/releases/SOURCES). Downloads of all 19 versions matched their SHA-256 checksums. An isolated installation of the downloaded 2.3.0 gem passed CLI version, configuration validation and a stubbed SDK read.

### 1. Follow-up review

- [ ] Review [migration guidance](MIGRATION.md) for stricter input validation, ENV naming and refresh behavior.
- [ ] Triage the historical Gitleaks finding in the README example at `3bec3c5`, line 124. The current checkout scanned clean. Check whether the example was synthetic without copying its value into logs. If it was a real credential, notify the owner privately and verify revocation.
- [ ] Run `COVERAGE_GATE=1 bundle exec rake`, `bundle exec ruby -Ilib integration/examples.rb` and `examples/localstack/run.sh`. Confirm the exact candidate passes all CI jobs.
- [ ] Review the four surviving mutations from the six-method run (310 of 314 detected). Run `QUALITY_TOOLS=1 bundle exec ruby integration/mutations.rb`. Inspect `Cache#invalidate` and `Validator#string?`. Add regression tests for meaningful differences and document equivalent cases.

### 2. Complete optional integration checks

- [ ] **Live AWS read.** The last attempt failed with `InvalidClientTokenId` during identity verification and `UnrecognizedClientException` during creation. No test secret was created. Refresh credentials locally for profile `default` and verify the intended test account with `aws sts get-caller-identity --profile default --region us-east-1`.
- [ ] In that test account, create one uniquely named temporary plaintext fixture containing synthetic data. Follow the [live read instructions](CONTRIBUTING.md#optional-live-read) using its full ARN. Record only the outcome. Schedule deletion of that fixture even if the read fails, using a seven-day recovery window. Verify cleanup. Keep fixture management outside the gem.
- [ ] Exercise the [Hanami provider](examples/hanami/secrets.rb) in a sample app. Verify registration, read-only access and shutdown.
- [ ] Exercise [ActiveRecord rotation](examples/rails/rotation.rb) with a disposable PostgreSQL database. Drain active work, rotate credentials, reconnect, verify a query and test rollback.
- [ ] Run the [Kubernetes Job](examples/kubernetes/job.yaml) in an isolated namespace with a real test image and scoped workload identity. CI already validates the manifest and runs the Docker image locally.
- [ ] Review the first weekly 600-second stress run and compare the scale results with [the benchmark baseline](BENCHMARKS.md). Track both latency and heap growth.

### 3. GitHub release history

[GitHub Releases](https://github.com/alekpopovic/aws-secrets-manager/releases) and [GitHub Packages](https://github.com/alekpopovic/aws-secrets-manager/packages) cover all 19 versions through [2.3.0](https://github.com/alekpopovic/aws-secrets-manager/releases/tag/2.3.0). The [package workflow](https://github.com/alekpopovic/aws-secrets-manager/actions/runs/52780436262) added eight missing versions. Each release includes the RubyGems archive and its SHA-256 file. See [tag revisions](releases/TAGS) and [all checksums](releases/ALL_SHA256SUMS).

Historical tags include both numeric and v-prefixed names. Keep these tags intact. Use the standard release workflow for future versions. The historical uploads have no new build attestations or SPDX inventories.

- [ ] Check the [published API documentation](https://www.alekpopovic.com/aws-secrets-manager/).

### Deferred owner task — RubyGems OIDC

OIDC is deferred independently of the release checklist. Keep the existing token fallback in place.

- [ ] When resumed, register the RubyGems Trusted Publisher for `alekpopovic/aws-secrets-manager` and `gem-push.yml`.
- [ ] Dispatch the Release workflow manually from main to check trust without publishing.
- [ ] On a later release, verify that the trusted credentials step published the gem and the registry checksum matched. Remove the fallback only after that succeeds.

## Scope

Keep runtime dependencies limited to the Secrets Manager SDK. The production API reads secrets and manages local state. Automated fixture creation and deletion are restricted to the loopback LocalStack test. The optional live integration script only reads an explicitly supplied ARN.
