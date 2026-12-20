# -----------------------------------------------------------------------------
# versions.tf (eks stack)
# Same S3 bucket as Project 1, but a DIFFERENT key (folder) for this stack.
# This stack is the EXPENSIVE one: create it at the start of a session and
# destroy it at the end. The bootstrap stack (ECR + OIDC) can stay.
# -----------------------------------------------------------------------------
terraform {
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  backend "s3" {
    bucket       = "tfstate-pratham-91827"
    key          = "project2/eks/terraform.tfstate"
    region       = "ap-south-1"
    encrypt      = true
    use_lockfile = true
  }
}
