# KSA Cloud and Controls

Terraform modules for teams building governed AWS environments in Saudi Arabia. This preview covers organization logging. It assumes an existing AWS organization. It makes no certification or regulatory compliance claim.

## Start here

- [Organization logging](modules/org-logging/README.md) explains the account boundary, KMS configuration and retention schedule.
- [Complete example](examples/complete/main.tf) connects the management and archive providers.
- The repository root groups modules. Call the individual module from your configuration.

For a local checkout placed next to your configuration, use the following source and supply both AWS providers.

```hcl
module "archive" {
  source = "../terraform-aws-ksa-cloud-controls/modules/org-logging"
  providers = {
    aws             = aws
    aws.log_archive = aws.log_archive
  }
}
```

The minimal example uses SSE-S3. See the complete example for a customer-managed KMS key. After a release, Git consumers can select the module with the subdirectory suffix `//modules/org-logging` and pin the reviewed commit.

## Validate without AWS credentials

Run from the repository root with Terraform 1.10.5 and provider registry access.

```sh
terraform fmt -check -recursive
terraform -chdir=modules/org-logging init -backend=false -input=false
terraform -chdir=modules/org-logging test
terraform -chdir=examples/complete init -backend=false -input=false
terraform -chdir=examples/complete validate
terraform -chdir=examples/complete test
```

The module has eleven mocked plans and the caller has two. These checks do not verify live cross-account delivery. Before operational use, inspect a newly delivered object version for encryption, key identity and retention.

[MIT license](LICENSE)
