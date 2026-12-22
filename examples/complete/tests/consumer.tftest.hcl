mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111111111111" }
  }
  mock_data "aws_region" {
    defaults = { region = "eu-central-1" }
  }
  mock_data "aws_organizations_organization" {
    defaults = { id = "o-abcdefghij" }
  }
}

mock_provider "aws" {
  alias = "log_archive"
}

variables {
  region                = "eu-central-1"
  management_account_id = "111111111111"
  archive_account_id    = "222222222222"
  archive_role_arn      = "arn:aws:iam::222222222222:role/ExampleArchive"
  kms_key_arn           = "arn:aws:kms:eu-central-1:222222222222:key/11111111-2222-3333-4444-555555555555"
}

run "consumer_retention" {
  command = plan
  assert {
    condition     = output.retention.mode == "GOVERNANCE" && output.retention.days == 90
    error_message = "The caller's retention settings must reach the module output."
  }
}

run "reject_mismatched_key_region" {
  command = plan
  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:222222222222:key/11111111-2222-3333-4444-555555555555"
  }
  expect_failures = [var.kms_key_arn]
}
