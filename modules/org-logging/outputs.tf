output "trail_arn" {
  description = "ARN of the organization trail - reference for Audit Manager and alerting later."
  value       = aws_cloudtrail.org.arn
}

output "bucket_name" {
  description = "Name of the log-archive bucket."
  value       = aws_s3_bucket.logs.id
}

output "bucket_arn" {
  description = "ARN of the log-archive bucket."
  value       = aws_s3_bucket.logs.arn
}

output "object_lock" {
  description = "The lock posture actually deployed - export alongside evidence."
  value = {
    mode = var.object_lock_mode
    days = var.object_lock_days
  }
}
