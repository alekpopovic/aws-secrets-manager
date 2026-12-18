# Roadmap

## Implemented on main

- 2.0.1 fixes rotation ownership, missing-field behavior, validation and event status.
- 2.1 adds isolated synchronization, per-secret LRU caching, bounded waiting and parallel batch processing.
- 2.2 adds typed reads, nested paths, policy checks, plans, health and expanded events.
- 2.3 includes CLI commands, Rails tasks, observability adapters and deployment examples.

The 2.3 source also includes strict input parsing, bounded caches by payload bytes, regional failover, role providers, optional cache warming, schema validation, CLI diagnostics, Rack readiness, Rails reload integration and reproducible package checks.

Milestones describe source changes. Check RubyGems for published versions.

## Resume here — 2.3.0 release candidate

At `e48493c` the [Ruby matrix and quality checks](https://github.com/alekpopovic/aws-secrets-manager/actions/runs/50395213371) passed. The local suite had 189 examples, 99.62% line coverage and 98.96% branch coverage. The gem was built and installed in isolation. The latest repository tag at this checkpoint was `v2.0.0`. No 2.3.0 publication was attempted.

### 1. Review the candidate

- [ ] Compare current main with `e48493c`, check the latest tags and RubyGems versions, and confirm which commit to release. Review [migration guidance](MIGRATION.md) for stricter input validation, ENV naming and refresh behavior.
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

### 3. Publish and verify 2.3.0

- [ ] Confirm the version and changelog match, update the release date and review the [release workflow](.github/workflows/gem-push.yml). Check registry permissions and availability of the existing release token without displaying it.
- [ ] When ready to publish, push the matching version tag once. This triggers publication to RubyGems and GitHub Packages and creates a GitHub Release. If any step fails, inspect both registries before retrying.
- [ ] Verify the release assets include the gem, SHA-256 file and SPDX inventory. Check the provenance attestation and confirm the downloaded RubyGems artifact matches the build using `ruby integration/verify_release.rb path/to/gem`.
- [ ] Install the published version outside the checkout. Run the CLI version and validation commands, confirm a stubbed SDK read, and check the [published API documentation](https://www.alekpopovic.com/aws-secrets-manager/).
- [ ] Record the tag, release link, CI run and any remaining follow-ups here.

### Deferred owner task — RubyGems OIDC

OIDC is deferred independently of the release checklist. Keep the existing token fallback in place.

- [ ] When resumed, register the RubyGems Trusted Publisher for `alekpopovic/aws-secrets-manager` and `gem-push.yml`.
- [ ] Dispatch the Release workflow manually from main to check trust without publishing.
- [ ] On a later release, verify that the trusted credentials step published the gem and the registry checksum matched. Remove the fallback only after that succeeds.

## Scope

Keep runtime dependencies limited to the Secrets Manager SDK. The production API reads secrets and manages local state. Automated fixture creation and deletion are restricted to the loopback LocalStack test. The optional live integration script only reads an explicitly supplied ARN.
