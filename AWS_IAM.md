# AWS access and regional settings

Use a workload credential provider and scope permissions to the resources needed by that process. See the [AWS Secrets Manager authorization reference](https://docs.aws.amazon.com/service-authorization/latest/reference/list_awssecretsmanager.html).

| Feature | API action |
| --- | --- |
| Direct reads, check, plan, diff, exec | secretsmanager:GetSecretValue |
| Batch reads | secretsmanager:BatchGetSecretValue plus read permission for each item |
| Metadata, doctor, describe, changed? | secretsmanager:DescribeSecret |
| versions | secretsmanager:ListSecretVersionIds |
| Role provider | sts:AssumeRole on the intended role |

Review key policies when using a customer-managed KMS key. Keep test fixtures in a dedicated account. The integration script reads exactly the ARN given in ASM_TEST_SECRET_ARN using ASM_TEST_PROFILE and ASM_TEST_REGION. It prints no payload.

```ruby
manager.config.assume_role(role_arn: ENV.fetch("ROLE_ARN"), session_name: "app", region: "eu-west-1")
manager.config.failover_regions = { "eu-west-1" => "eu-west-2" }
manager.config.circuit_threshold = 3
manager.config.circuit_cooldown = 30
manager.config.operation_timeout = 5
```

AssumeRole creates a refreshing SDK provider. Alternatively set `regional_credentials` to a map of region strings to SDK credential providers. An explicitly injected default-region client takes precedence. Configure the replica region's credentials separately.

Failover is disabled by default. Use it only for matching replicated names with equivalent access rules. An explicit ARN stays in its configured region. A transient failure can trigger one alternate attempt. Access failures never trigger failover. The optional breaker tracks transient errors per region and opens for the cooldown after the configured threshold. Zero disables it. The read budget covers a group of SDK value requests and regional retries. Configure SDK socket timeouts separately. Metadata operations and application callbacks have independent timing.
