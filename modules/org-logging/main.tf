# ---------------------------------------------------------------------------
# org-logging: the organization's memory, made unrewritable.
#
# What this module does, in plain words:
#   1. Creates the log bucket in a DEDICATED log-archive account, with
#      S3 Object Lock enabled at creation.
#   2. Creates one organization-wide CloudTrail in the management account,
#      multi-region, with log file validation on, writing into that bucket.
#   3. Applies lifecycle rules so old logs get cheaper, then expire.
#
# Decision record: docs/adr/ADR-003-tamper-proof-logging.md
# CRF domain: Logical Security - logs protected from tampering and retained.
#
# TWO PROVIDERS, ON PURPOSE:
#   The trail must live in the management account; the bucket must live in the
#   log-archive account so no workload admin can touch the history. One module
#   therefore needs two AWS identities. The caller passes them as:
#     providers = {
#       aws             = aws              # management account
#       aws.log_archive = aws.log_archive  # assumes role into log-archive
#     }
#   See the example for the assume-role wiring.
# ---------------------------------------------------------------------------

data "aws_caller_identity" "management" {}

data "aws_organizations_organization" "this" {}

# The trail inherits its region from the management provider, so the bucket
# policy must read that SAME source. Deriving it here instead of taking a
# hand-typed variable removes the chance of the two drifting apart - a mismatch
# would authorise a trail ARN that does not exist, and CloudTrail's writes would
# be denied with InsufficientS3BucketPolicyException.
data "aws_region" "management" {}

locals {
  bucket_name = "${var.bucket_name_prefix}-${data.aws_caller_identity.management.account_id}"

  # Written once, used by all three bucket-policy statements.
  trail_arn = "arn:aws:cloudtrail:${data.aws_region.management.region}:${data.aws_caller_identity.management.account_id}:trail/${var.trail_name}"
  common_tags = merge(var.tags, {
    ManagedBy = "ksa-landing-zone/org-logging"
  })
}

# --- 1. The bucket: created lock-enabled, in the log-archive account ---------
# Enable Object Lock at creation. Wait for the default retention rule before
# starting delivery so the first log versions also receive retention.

resource "aws_s3_bucket" "logs" {
  provider = aws.log_archive

  bucket              = local.bucket_name
  object_lock_enabled = true
  tags                = local.common_tags
}

# Object Lock requires versioning (each locked "object" is really a version).
resource "aws_s3_bucket_versioning" "logs" {
  provider = aws.log_archive
  bucket   = aws_s3_bucket.logs.id

  versioning_configuration {
    status = "Enabled"
  }
}

# The lock itself. Mode and days come from variables - GOVERNANCE by default,
# COMPLIANCE only as a conscious, validated opt-in (see variables.tf and
# ADR-003 for the reasoning; short version: never default the irreversible).
resource "aws_s3_bucket_object_lock_configuration" "logs" {
  provider = aws.log_archive
  bucket   = aws_s3_bucket.logs.id

  rule {
    default_retention {
      mode = var.object_lock_mode
      days = var.object_lock_days
    }
  }

  depends_on = [aws_s3_bucket_versioning.logs]
}

# No log bucket should ever be publicly reachable, in any way, ever.
resource "aws_s3_bucket_public_access_block" "logs" {
  provider = aws.log_archive
  bucket   = aws_s3_bucket.logs.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Encryption at rest. SSE-S3 by default; pass a KMS key ARN to upgrade
# (key design gets its own decision in the encryption-baseline step).
resource "aws_s3_bucket_server_side_encryption_configuration" "logs" {
  provider = aws.log_archive
  bucket   = aws_s3_bucket.logs.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = var.kms_key_arn == null ? "AES256" : "aws:kms"
      kms_master_key_id = var.kms_key_arn
    }
  }
}

# Lifecycle: logs get cheaper as they age, then expire. Note the relationship
# with the lock: expiration only deletes versions whose retention has ALREADY
# lapsed - the lock always wins. Keep expiration_days >= object_lock_days or
# storage lingers in a zombie state (expired-but-locked).
resource "aws_s3_bucket_lifecycle_configuration" "logs" {
  provider = aws.log_archive
  bucket   = aws_s3_bucket.logs.id

  rule {
    id     = "age-out"
    status = "Enabled"

    filter {}

    transition {
      days          = var.transition_to_ia_days
      storage_class = "STANDARD_IA"
    }

    expiration {
      days = var.expiration_days
    }

    noncurrent_version_expiration {
      noncurrent_days = var.expiration_days
    }
  }

  depends_on = [aws_s3_bucket_object_lock_configuration.logs]
}

# Bucket policy: exactly two grants, both to the CloudTrail SERVICE, both
# pinned to THIS organization's trail via aws:SourceArn - so no other account
# and no other trail can write here. bucket-owner-full-control ensures the
# log-archive account owns what lands, not the writer.
resource "aws_s3_bucket_policy" "logs" {
  provider = aws.log_archive
  bucket   = aws_s3_bucket.logs.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "CloudTrailAclCheck"
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = "s3:GetBucketAcl"
        Resource  = aws_s3_bucket.logs.arn
        Condition = {
          StringEquals = {
            "aws:SourceArn" = local.trail_arn
          }
        }
      },
      # AWS documents THREE statements for an organization trail. This one covers
      # the management account's own path. It matters if the trail is ever
      # converted from an organization trail to a single-account trail - without
      # it, that conversion silently stops delivering logs.
      {
        Sid       = "CloudTrailWriteManagementAccount"
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = "s3:PutObject"
        Resource  = "${aws_s3_bucket.logs.arn}/AWSLogs/${data.aws_caller_identity.management.account_id}/*"
        Condition = {
          StringEquals = {
            "s3:x-amz-acl"  = "bucket-owner-full-control"
            "aws:SourceArn" = local.trail_arn
          }
        }
      },
      # The organization path: where every member account's logs actually land.
      {
        Sid       = "CloudTrailWriteOrganization"
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = "s3:PutObject"
        Resource  = "${aws_s3_bucket.logs.arn}/AWSLogs/${data.aws_organizations_organization.this.id}/*"
        Condition = {
          StringEquals = {
            "s3:x-amz-acl"  = "bucket-owner-full-control"
            "aws:SourceArn" = local.trail_arn
          }
        }
      }
    ]
  })

  depends_on = [aws_s3_bucket_public_access_block.logs]
}

# --- 2. The trail: one, organization-wide, validated ------------------------
# is_organization_trail makes every current AND future member account log here
# automatically - a new account is governed from its first API call.
# enable_log_file_validation adds a signed digest chain, so evidence can prove
# not only WHAT was logged but that nothing was altered afterward.

resource "aws_cloudtrail" "org" {
  name                          = var.trail_name
  s3_bucket_name                = aws_s3_bucket.logs.id
  is_organization_trail         = true
  is_multi_region_trail         = true
  include_global_service_events = true
  enable_log_file_validation    = true
  tags                          = local.common_tags

  # Encrypt the log FILES with a key you control, not only the bucket. Setting
  # it here means CloudTrail encrypts before writing; relying on the bucket
  # default alone leaves the choice to S3. The key policy must name this trail -
  # see ADR-009, which explains why the ordinary service grant does not reach a
  # trail running in another account.
  kms_key_id = var.kms_key_arn

  depends_on = [
    aws_s3_bucket_policy.logs,
    aws_s3_bucket_object_lock_configuration.logs,
    aws_s3_bucket_server_side_encryption_configuration.logs,
  ]
}
