# CLI commands and exit codes

Run `aws-secrets-manager COMMAND --help`. Options follow the command. Use `-c FILE` to override `config/secrets_manager.yml` and `-e NAME` for an environment section. Output is uncolored. The CLI accepts `--no-color`, `--quiet` and `--json`. Quiet mode suppresses CLI messages. A process launched by exec controls its own output.

| Command | Effect |
| --- | --- |
| init | Create a starter file exclusively with mode 0600 |
| schema | Print the JSON Schema for one configuration section. Use validate for semantic checks |
| validate, list | Validate offline or list identifiers and types |
| doctor | Check required metadata using DescribeSecret |
| check | Fetch values and verify exports and conflicts without writes |
| plan, diff | Print action groups with ENV names. diff omits unchanged and skipped names |
| describe | Print selected rotation metadata |
| versions | Print version identifiers, labels and creation dates |
| exec | Load ENV and replace the process with the exact argument vector |
| version | Print installed version |
| completion | Generate shell code for bash, zsh or fish |

```sh
aws-secrets-manager validate -c examples/docker/secrets.yml
aws-secrets-manager list --json -c examples/docker/secrets.yml
aws-secrets-manager completion bash
```

Use `aws-secrets-manager exec -c config/secrets_manager.yml -- bundle exec puma` to launch a server. Keep identifiers and ENV names private. Never put credentials on a command line.

Exit 0 indicates success. Exit 1 covers usage, conflicts, invalid definitions and other failures. Exit 2 indicates configuration failure. Exit 3 indicates a missing secret or rejected access or credentials. Exit 4 indicates other fetch failures. Successful exec passes control to the child.
