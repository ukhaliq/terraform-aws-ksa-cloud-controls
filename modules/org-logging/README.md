# AWS organization logging

Route an existing AWS organization's multi-region CloudTrail to a dedicated archive account. The module creates the trail and a new versioned S3 bucket. It enables Object Lock, blocks public access and configures lifecycle rules. The trail waits for the bucket policy, default encryption and default retention.

## How events reach the archive

```mermaid
flowchart TD
    Members["AWS organization accounts"] -->|Management events| Trail
    subgraph Management["Management account"]
        Trail["Multi-region CloudTrail"]
    end
    subgraph Archive["Log archive account"]
        Key["Optional customer-managed KMS key"]
        Bucket["Versioned S3 bucket"]
        Lock["Default Object Lock retention"]
        Lifecycle["Standard-IA and expiration rules"]
        Lock -->|Protect new versions| Bucket
        Lifecycle -->|Manage versions| Bucket
    end
    Trail -->|Log and digest files| Bucket
    Trail -.->|When configured| Key
    Bucket -.->|Default encryption| Key
```

The management provider creates the trail. The archive provider configures S3 and restricts CloudTrail writes to the expected source ARN and log prefixes. Supplying a KMS key sets it on both the trail and bucket. Inspect an actual log file to verify the result. A bucket default alone cannot establish how a service encrypted an individual write.

## Before using this module

The default AWS provider represents the management account. Pass the archive account provider as `aws.log_archive`. Use an existing organization and configure CloudTrail trusted access. A standalone member account cannot serve as the management account for this example. This module assumes the commercial AWS partition.

Use Terraform 1.10 or later and AWS provider 6.x. The example uses 6.75.0. To check the package without AWS credentials, run these commands from the module directory with access to the provider registry.

```sh
terraform fmt -check -recursive
terraform init -backend=false -input=false
terraform test
terraform -chdir=../../examples/complete init -backend=false -input=false
terraform -chdir=../../examples/complete validate
terraform -chdir=../../examples/complete test
```

Run `terraform validate` from `../../examples/complete`. This root supplies both AWS provider configurations to the child module. Running validation directly in the module directory leaves the required `aws.log_archive` alias unbound. The module tests supply mocked providers separately.

The module suite has eleven mocked plans, including seven lifecycle boundary cases. The [caller example](../../examples/complete/main.tf) has two more. Both use fictional identities. A successful plan checks declared configuration. It cannot establish whether AWS accepts a key policy or applies retention to new objects.

## Inputs

| Input | Default | Use |
| --- | --- | --- |
| trail_name | lz-org-trail | Match the trail name in the key policy. |
| bucket_name_prefix | lz-org-logs | The management account ID is appended to the prefix. Choose a unique prefix for a second installation. |
| kms_key_arn | null | Defaults to SSE-S3. Supplying a key configures both CloudTrail and the bucket default. Use a key in the bucket region and authorize the management account trail ARN in its policy. |
| object_lock_mode | GOVERNANCE | Authorized principals can bypass governance retention. COMPLIANCE prevents early removal of protected versions. |
| object_lock_days | 60 | Positive whole days of default retention for new versions. |
| transition_to_ia_days | 30 | Use at least 30 days for Standard-IA and choose a value below expiration. |
| expiration_days | 365 | At least the retention period. Lifecycle also expires noncurrent versions on their own schedule. |
| tags | {} | Additional resource tags. |

## Choosing a retention schedule

All three day counts must be whole numbers. Default retention must be at least one day. The Standard-IA transition must occur on day 30 or later. Expiration must follow transition and may equal the retention period.

| Retention | Transition | Expiration | Result |
| ---: | ---: | ---: | --- |
| 60 | 30 | 365 | Default |
| 60 | 30 | 60 | Accepted at the retention boundary |
| 60 | 29 | 365 | Rejected because transition is too early |
| 60 | 60 | 60 | Rejected because both lifecycle actions coincide |

**Upgrade check.** Earlier versions accepted some invalid schedules. Review existing day counts before adopting this candidate. Resource names and default day counts are unchanged.

## Outputs and operational checks

Use `trail_arn`, `bucket_name` and `bucket_arn` to locate the resources. The `object_lock` output echoes the requested mode and days. It does not inspect S3.

For a separately authorized live deployment, verify delivery from a member account, then inspect the first new log object version for encryption, key identity, lock mode and retain-until date. Changing the default does not rewrite older versions. Budget for storage, KMS requests and any additional trail copies. Retained versions can prevent bucket deletion.

This module supports audit logging. Regulatory compliance depends on the deployment and its operating controls.
