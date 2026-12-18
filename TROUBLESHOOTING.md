# Troubleshooting

| Symptom | What to check |
| --- | --- |
| ValidationError | Check the secret name, type, version lengths and allowed options. Only a named load accepts options. |
| ConfigurationError | Check region, SDK option keys, timeouts, callbacks and YAML structure. |
| EnvConflictError | Run plan. Check normalized duplicates, protected names, existing variables and manual changes. |
| StaleLoadError | Check for competing reloads, overlapping definitions or a changed configuration. Retry with current settings. |
| SecretNotFoundError | Check region and ARN. Distinguish a missing JSON field from a missing secret. |
| AccessDeniedError | Check workload identity, secret resource policy, requested operation and KMS policy. Defaults never bypass denial. |
| InvalidSecretFormatError | Check payload bytes, JSON nesting, nulls, field types and NUL bytes. Use fetch for binary data. |
| Refresh stops after fork | Run after_fork! in each child. Recreate any injected clients. Check refresh_running? and last_refresh_error. |
| CLI exits with status 1 | Check the named error class, configuration path and environment section. Use validate before doctor. |
| RubyGems OIDC fails | The gem owner must register repository alekpopovic/aws-secrets-manager and workflow gem-push.yml under Trusted Publishers. Run the manual Release check before tagging. |

Avoid printing raw responses, credentials, the environment, SDK wire logs or command lines with embedded secrets. Include only the gem version, sanitized error class and a minimal dummy reproduction when reporting a problem.
