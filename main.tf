terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = {
      source                = "hashicorp/aws"
      version               = "~> 6.0"
      configuration_aliases = [aws.log_archive]
    }
  }
}

variable "trail_name" {
  description = "Organization trail name used in the KMS policy."
  type        = string
  default     = "lz-org-trail"
  nullable    = false
}

variable "bucket_name_prefix" {
  description = "Archive bucket prefix before the management account ID."
  type        = string
  default     = "lz-org-logs"
  nullable    = false
}

variable "kms_key_arn" {
  description = "Optional key for the trail and archive. Null selects SSE-S3."
  type        = string
  default     = null
}

variable "object_lock_mode" {
  description = "Default retention mode for new archive versions."
  type        = string
  default     = "GOVERNANCE"
  nullable    = false
}

variable "object_lock_days" {
  description = "Whole days of default retention for new versions."
  type        = number
  default     = 60
  nullable    = false
}

variable "transition_to_ia_days" {
  description = "Transition eligible log objects to Standard-IA after at least 30 days."
  type        = number
  default     = 30
  nullable    = false
}

variable "expiration_days" {
  description = "Expire after transition and no earlier than the end of default retention."
  type        = number
  default     = 365
  nullable    = false
}

variable "tags" {
  description = "Additional tags for the resources created by the logging module."
  type        = map(string)
  default     = {}
  nullable    = false
}

module "logging" {
  source = "./modules/org-logging"
  providers = {
    aws             = aws
    aws.log_archive = aws.log_archive
  }

  trail_name            = var.trail_name
  bucket_name_prefix    = var.bucket_name_prefix
  kms_key_arn           = var.kms_key_arn
  object_lock_mode      = var.object_lock_mode
  object_lock_days      = var.object_lock_days
  transition_to_ia_days = var.transition_to_ia_days
  expiration_days       = var.expiration_days
  tags                  = var.tags
}

output "trail_arn" {
  description = "Organization trail ARN."
  value       = module.logging.trail_arn
}

output "bucket_name" {
  description = "Archive bucket name."
  value       = module.logging.bucket_name
}

output "bucket_arn" {
  description = "Archive bucket ARN."
  value       = module.logging.bucket_arn
}

output "object_lock" {
  description = "Requested default retention. Verify actual retention on an S3 object version."
  value       = module.logging.object_lock
}
