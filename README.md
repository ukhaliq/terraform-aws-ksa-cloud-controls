# KSA Cloud and Controls

**Where did the first CloudTrail log land, which key encrypted it, and when can it be deleted?**

This Terraform module creates an organization trail and a dedicated S3 archive in a second account. It sets retention before starting the trail and can configure the same customer-managed key on the trail and the bucket. The first release covers audit logging for teams operating AWS environments in Saudi Arabia. It assumes an existing organization and makes no regulatory certification claim.

[Complete root example](examples/root/main.tf) · [Input reference](modules/org-logging/README.md) · [MIT license](LICENSE)

## How the first write is prepared

```mermaid
flowchart TD
    subgraph Archive["Log archive account"]
        B["Versioned S3 bucket"] --> L["Default Object Lock retention"]
        B --> E["Default encryption"]
        B --> P["Delivery policy"]
    end
    L --> T
    E --> T
    P --> T
    subgraph Management["Management account"]
        T["Start organization trail"]
    end
    T --> F["Inspect the first log object version in S3"]
```

The arrows show deployment order. The final inspection is an operator check. A bucket default alone cannot establish which key encrypted a specific delivery.

## Choose one entry point

For a fresh installation, use the root module. An existing consumer of [modules/org-logging](modules/org-logging/README.md) can keep the [direct example](examples/complete/main.tf). Both create the same resources. Switching paths changes Terraform addresses. Review state migration before switching, and never apply both examples to the same archive.

The following example assumes a local checkout beside your Terraform project. Configure the default AWS provider for the management account and the alias for a separate archive account. Enable CloudTrail trusted access and authorize the trail in the archive key policy before deployment.

```hcl
module "archive" {
  source = "../terraform-aws-ksa-cloud-controls"
  providers = {
    aws             = aws
    aws.log_archive = aws.log_archive
  }

  trail_name       = "example-org-trail"
  kms_key_arn      = var.archive_key_arn
  object_lock_mode = "GOVERNANCE"
  object_lock_days = 90
  expiration_days  = 365
}
```

Omit the key for SSE-S3. The defaults are 60 days of governance retention, Standard-IA transition after 30 days for eligible objects, and expiration after 365 days. Retained object versions can delay deletion and incur storage costs.

## Test without AWS credentials

Use Terraform 1.10.5 with access to the provider registry. From a clean checkout run the following in Bash.

```bash
set -e
terraform fmt -check -recursive
for dir in modules/org-logging examples/complete examples/root; do
  terraform -chdir="$dir" init -backend=false -input=false
  if [[ "$dir" == examples/* ]]; then
    terraform -chdir="$dir" validate
  fi
  terraform -chdir="$dir" test
done
```

The module has eleven mocked plans. Each example runs the same two caller checks through a different path. Validate through the examples because they supply both provider configurations.

## What to verify in AWS

1. Confirm a new event from a member account arrives in the expected archive prefix.
2. Inspect that log object version for its encryption algorithm and key ID. Compare them with the intended key.
3. Confirm its retention mode and retain-until timestamp against the configured schedule. The Terraform output describes the requested setting.
4. Record the test date and module revision. Keep account IDs, bucket names and raw logs out of public reports.

Live cross-account delivery and first-object retention remain unverified for this revision.
