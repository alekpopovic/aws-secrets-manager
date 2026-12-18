# Configuration and validation

Use a separate manager per credential boundary. Configure it before starting background jobs. An exception from the configuration block discards the proposal. Changing an SDK client or its options also drops prior ENV ownership on the next operation.

## A read-only process

```ruby
require "aws_secrets_manager"

store = AwsSecretsManager::Manager.new(region: "eu-west-1", env_enabled: false, cache_ttl: 60)
store.config.secret("app/database", type: :key_value) do |schema|
  schema.string(:host, required: true)
  schema.integer(:port, default: 5432, validate: ->(port) { (1..65535).cover?(port) })
  schema.field(:mode, cast: ->(value) { value.downcase })
end
```

Use `store.fetch_all` for configured schema checks. Schemas preserve undeclared fields. A default applies only to a missing field. Direct `fetch` and bound `secret(name).dig` take their own options. Custom conversion and validation run in your application. Keep their output and exceptions free of secrets.

## Operation selection

| Need | Call |
| --- | --- |
| One required value | `store.fetch!("name")` |
| Nested typed field | `store.secret("db").dig(:hosts, 0, :port, cast: :integer)` |
| Ordered partial results | `store.fetch_many(["a", "b"])` returns one result per input with value, error class and success? |
| Warm configured entries | `store.preload!` returns the number found |
| Read through a cache miss | `store.refresh!("name", type: :key_value)` |
| Release local resources | `store.close` stops workers and resets configuration. Existing ENV values remain |

## Export policy

Use `strict: true` to require a prefix and explicit JSON field selections. A standalone `require_prefix` or `require_allowlist` enables one constraint. Set `env_enabled: false` to reject all export entry points, including the legacy loader. Keep protected names enabled. The AWS path `secret_prefix` is independent of the ENV `prefix`. Use `as` to select a stable ENV name for a plaintext ARN.

`validate!` checks known target collisions offline. Dynamic fields still need `plan`. Limits default to 65,536 secret bytes, JSON depth 100 and 1,000 staged fields. JSON rejects repeated keys. YAML accepts one document up to 1 MiB, nesting up to 64 parser nodes, scalar mapping keys, no aliases or duplicate keys. The YAML root accepts region, prefix and secrets. Put callables, credential providers, caches and read policy in Ruby.

Rails applications can supply a trusted `config/asm.yml` via `config.aws_secrets_manager.config_for = :asm`. Rails evaluates its own configuration format. Keep it under application control. For generated configuration run `bin/rails g aws_secrets_manager:install --yaml --strict --prefix=APP_ --secret=app/db --only host port`.
