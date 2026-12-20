# -----------------------------------------------------------------------------
# providers.tf (bootstrap stack)
# Configures the AWS provider (the "plugin" that talks to AWS APIs).
# default_tags = every resource gets these tags automatically, so you can find
# (and cost-track) everything from this project in the console.
# -----------------------------------------------------------------------------
provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project   = var.project_name
      Stack     = "bootstrap"
      ManagedBy = "terraform"
    }
  }
}
