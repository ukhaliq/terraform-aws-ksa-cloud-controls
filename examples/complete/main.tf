terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "= 6.75.0"
    }
  }
}

variable "region" {
  type = string
}

variable "management_account_id" {
  type = string
}

variable "archive_account_id" {
  type = string
  validation {
    condition     = var.archive_account_id != var.management_account_id
    error_message = "Use a separate archive account."
  }
}

variable "archive_role_arn" {
  type = string
  validation {
    condition     = startswith(var.archive_role_arn, "arn:aws:iam::${var.archive_account_id}:role/")
    error_message = "The role must belong to the archive account."
  }
}

variable "kms_key_arn" {
  type = string
  validation {
    condition     = startswith(var.kms_key_arn, "arn:aws:kms:${var.region}:${var.archive_account_id}:key/")
    error_message = "Use an archive key in the selected region."
  }
}

provider "aws" {
  region              = var.region
  allowed_account_ids = [var.management_account_id]
}

provider "aws" {
  alias               = "log_archive"
  region              = var.region
  allowed_account_ids = [var.archive_account_id]
  assume_role {
    role_arn = var.archive_role_arn
  }
}

module "archive" {
  source = "../../modules/org-logging"

  providers = {
    aws             = aws
    aws.log_archive = aws.log_archive
  }

  trail_name       = "example-org-trail"
  kms_key_arn      = var.kms_key_arn
  object_lock_mode = "GOVERNANCE"
  object_lock_days = 90
  expiration_days  = 365
}

output "retention" {
  value = module.archive.object_lock
}
