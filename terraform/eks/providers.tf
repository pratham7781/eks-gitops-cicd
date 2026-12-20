# -----------------------------------------------------------------------------
# providers.tf (eks stack) - AWS provider with default tags on every resource.
# -----------------------------------------------------------------------------
provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project   = var.project_name
      Stack     = "eks"
      ManagedBy = "terraform"
    }
  }
}
