# Roadmap

## Implemented on main

- 2.0.1 fixes rotation ownership, missing-field behavior, validation and event status.
- 2.1 adds isolated synchronization, per-secret LRU caching, bounded waiting and parallel batch processing.
- 2.2 adds typed reads, nested paths, policy checks, plans, health and expanded events.
- 2.3 includes CLI commands, Rails tasks, observability adapters and deployment examples.

Milestones describe source changes. Check RubyGems for published versions.

## Release notes

**Deferred OIDC setup.** Keep the existing RubyGems token fallback until Trusted Publisher is configured and a complete trusted release has been verified. This is follow-up work for the gem owner.

## Release readiness

- Register a RubyGems Trusted Publisher and verify the manual OIDC check.
- Confirm an actual OIDC publication and the downloaded checksum before removing the token fallback.
- Run the optional integration against a dedicated test account when a test secret and explicit profile are available.
- Review mutation survivors and extend implementation type checking beyond the current core components.

## Scope

Keep runtime dependencies limited to the Secrets Manager SDK. The production API reads secrets and manages local state. Creation and deletion of fixtures are restricted to the loopback LocalStack test.
