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

run "archive_defaults" {
  command = plan

  assert {
    condition = (
      aws_cloudtrail.org.is_organization_trail &&
      aws_cloudtrail.org.is_multi_region_trail &&
      aws_cloudtrail.org.include_global_service_events &&
      aws_cloudtrail.org.enable_log_file_validation
    )
    error_message = "Keep validated organization logging across all regions and global services."
  }

  assert {
    condition = (
      aws_s3_bucket.logs.object_lock_enabled &&
      aws_s3_bucket_versioning.logs.versioning_configuration[0].status == "Enabled" &&
      aws_s3_bucket_object_lock_configuration.logs.rule[0].default_retention[0].mode == "GOVERNANCE" &&
      aws_s3_bucket_object_lock_configuration.logs.rule[0].default_retention[0].days == 60
    )
    error_message = "The default archive must enable versioning and 60 days of governance retention."
  }

  assert {
    condition = (
      aws_s3_bucket_public_access_block.logs.block_public_acls &&
      aws_s3_bucket_public_access_block.logs.block_public_policy &&
      aws_s3_bucket_public_access_block.logs.ignore_public_acls &&
      aws_s3_bucket_public_access_block.logs.restrict_public_buckets
    )
    error_message = "All four public access blocks must remain enabled."
  }

  assert {
    condition     = one(aws_s3_bucket_server_side_encryption_configuration.logs.rule).apply_server_side_encryption_by_default[0].sse_algorithm == "AES256"
    error_message = "The no-key default must use SSE-S3."
  }
}

run "same_key_on_trail_and_bucket" {
  command = plan
  variables {
    kms_key_arn = "arn:aws:kms:eu-central-1:222222222222:key/11111111-2222-3333-4444-555555555555"
  }

  assert {
    condition = (
      aws_cloudtrail.org.kms_key_id == var.kms_key_arn &&
      one(aws_s3_bucket_server_side_encryption_configuration.logs.rule).apply_server_side_encryption_by_default[0].sse_algorithm == "aws:kms" &&
      one(aws_s3_bucket_server_side_encryption_configuration.logs.rule).apply_server_side_encryption_by_default[0].kms_master_key_id == var.kms_key_arn
    )
    error_message = "Set the selected key on CloudTrail itself and on the bucket default."
  }
}

run "reject_unknown_lock_mode" {
  command = plan
  variables {
    object_lock_mode = "INVALID"
  }
  expect_failures = [var.object_lock_mode]
}

run "reject_expiration_before_retention" {
  command = plan
  variables {
    expiration_days = 59
  }
  expect_failures = [var.expiration_days]
}
run "minimum_transition_and_equal_retention" {
  command = plan
  variables {
    transition_to_ia_days = 30
    object_lock_days      = 60
    expiration_days       = 60
  }
}

run "reject_transition_too_early" {
  command = plan
  variables {
    transition_to_ia_days = 29
  }
  expect_failures = [var.transition_to_ia_days]
}

run "reject_fractional_transition" {
  command = plan
  variables {
    transition_to_ia_days = 30.5
  }
  expect_failures = [var.transition_to_ia_days]
}

run "reject_fractional_retention" {
  command = plan
  variables {
    object_lock_days = 1.5
  }
  expect_failures = [var.object_lock_days]
}

run "reject_fractional_expiration" {
  command = plan
  variables {
    expiration_days = 60.5
  }
  expect_failures = [var.expiration_days]
}

run "reject_expiration_on_transition" {
  command = plan
  variables {
    transition_to_ia_days = 60
    expiration_days       = 60
  }
  expect_failures = [var.expiration_days]
}

run "reject_expiration_before_transition" {
  command = plan
  variables {
    transition_to_ia_days = 61
    expiration_days       = 60
  }
  expect_failures = [var.expiration_days]
}
