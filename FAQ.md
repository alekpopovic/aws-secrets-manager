# Frequently asked questions

### How can I avoid process-wide state?

Use an isolated manager with `env_enabled: false` and read values directly. ENV is shared by all managers and libraries in a process.

### Why did validate pass but plan fail?

Validation checks names, explicit aliases and known field selections locally. Only a read can reveal dynamic JSON fields, actual secret types, permissions and conflicts with current values.

### What happens when a field disappears?

The default policy retains values. Set `on_missing: :raise` to reject the load or `:remove` to remove unchanged managed fields within a matching configured projection.

### Can I log a result?

Manager internals and result wrappers redact inspect output. Direct return values, bound field reads, ENV and `ReadResult#value` contain real data. Keep them out of logs, debug dumps and exception context.

### Why does a configured schema differ from fetch?

Configured loads, plans, preloads and fetch_all use registered definitions. An independent fetch supplies its own options. Use fetch_many for per-item results when one failed read must not discard the other outcomes.

### How do I upgrade safely?

Read [migration guidance](MIGRATION.md), run validate and plan against test resources, then verify rotation and shutdown in a staging process. For names previously derived from AWS paths, use an explicit alias when retaining the old ENV key.
