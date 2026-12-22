variable "trail_name" {
  description = "Name of the organization CloudTrail."
  type        = string
  default     = "lz-org-trail"
}

variable "bucket_name_prefix" {
  description = "Prefix for the log bucket name. The management account ID is appended for global uniqueness."
  type        = string
  default     = "lz-org-logs"
}

variable "object_lock_mode" {
  description = <<-EOT
    S3 Object Lock mode for the log bucket.

    GOVERNANCE (default): objects cannot be deleted or shortened EXCEPT by
    principals explicitly granted s3:BypassGovernanceRetention who also pass
    the bypass header. Safe default for labs and iteration.

    COMPLIANCE: NO principal can delete or shorten retention until it expires.
    Not the bucket owner, not account root, not AWS Support. Irreversible by
    design - this is the production posture for regulated log archives, and it
    must be a conscious opt-in with retention confirmed (legal sign-off in
    real engagements). Never default the irreversible. See ADR-003.
  EOT
  type        = string
  default     = "GOVERNANCE"

  validation {
    condition     = contains(["GOVERNANCE", "COMPLIANCE"], var.object_lock_mode)
    error_message = "object_lock_mode must be GOVERNANCE or COMPLIANCE. COMPLIANCE is irreversible for the retention period - opt in consciously (ADR-003)."
  }
}

variable "object_lock_days" {
  description = "Default retention in days applied to every object version written. In COMPLIANCE mode this is unchangeable once written - size it with care."
  type        = number
  default     = 60

  validation {
    condition     = var.object_lock_days >= 1 && floor(var.object_lock_days) == var.object_lock_days
    error_message = "object_lock_days must be a positive whole number."
  }
}

variable "transition_to_ia_days" {
  description = "Days before log objects move to STANDARD_IA (cheaper, slightly slower). Minimum 30 per S3 rules."
  type        = number
  default     = 30

  validation {
    condition     = var.transition_to_ia_days >= 30 && floor(var.transition_to_ia_days) == var.transition_to_ia_days
    error_message = "Use a whole number of at least 30 days for the Standard-IA transition."
  }
}

variable "expiration_days" {
  description = "Lifecycle expiration threshold in whole days. Retained versions can remain billable beyond this threshold."
  type        = number
  default     = 365

  validation {
    condition = (
      floor(var.expiration_days) == var.expiration_days &&
      var.expiration_days >= var.object_lock_days &&
      var.expiration_days > var.transition_to_ia_days
    )
    error_message = "Use whole days for expiration. Expiration must be at least the retention period and later than the Standard-IA transition."
  }
}

variable "kms_key_arn" {
  description = <<-EOT
    Customer-managed KMS key for the log archive. Null means SSE-S3 (AES256),
    which is still encrypted - see ADR-009 for why that is not the same control.

    Set this and BOTH the bucket default and the trail itself use the key, so
    CloudTrail encrypts before writing rather than leaving the choice to S3.

    The key policy must name this trail explicitly. A trail running in the
    management account writing to a bucket in the log-archive account carries
    the MANAGEMENT account as aws:SourceAccount, so an ordinary service grant on
    the key does not match it, and a service principal has no
    aws:PrincipalOrgID so an organization grant does not either.

    Existing objects are NOT re-encrypted. S3 encrypts on write and Object Lock
    stops anything rewriting them, so the archive becomes permanently mixed:
    new objects on the key, older ones on SSE-S3.
  EOT
  type        = string
  default     = null
}

variable "tags" {
  description = "Tags applied to every taggable resource this module creates."
  type        = map(string)
  default     = {}
}
