terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
      # This module needs two identities: the management account (default aws)
      # for the trail, and the log-archive account (aws.log_archive) for the
      # bucket. The caller supplies both - see the example.
      configuration_aliases = [aws.log_archive]
    }
  }
}
