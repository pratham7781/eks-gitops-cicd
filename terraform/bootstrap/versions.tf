# -----------------------------------------------------------------------------
# versions.tf (bootstrap stack)
# Pins the Terraform + AWS provider versions and tells Terraform WHERE to keep
# its state file (the "memory" of what it built).
#
# State lives in your EXISTING S3 bucket under a NEW key, so Project 1 and
# Project 2 never overwrite each other. Think of the bucket as a filing cabinet
# and the key as a separate labelled folder in it.
# use_lockfile = true -> S3-native locking (no DynamoDB table needed) so two
# terraform runs can never change the same state at the same time.
# -----------------------------------------------------------------------------
terraform {
  # use_lockfile needs Terraform 1.10 or newer
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  backend "s3" {
    bucket       = "tfstate-pratham-91827"
    key          = "project2/bootstrap/terraform.tfstate"
    region       = "ap-south-1"
    encrypt      = true
    use_lockfile = true
  }
}
