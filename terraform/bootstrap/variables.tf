# -----------------------------------------------------------------------------
# variables.tf (bootstrap stack)
# Inputs for this stack. Values without a default are set in terraform.tfvars.
# -----------------------------------------------------------------------------
variable "aws_region" {
  description = "AWS region for all resources"
  type        = string
  default     = "ap-south-1"
}

variable "project_name" {
  description = "Name prefix used for tags and the IAM role name"
  type        = string
  default     = "eks-gitops-cicd"
}

variable "ecr_repo_name" {
  description = "Name of the ECR repository that stores the app images"
  type        = string
  default     = "flask-gitops-app"
}

variable "github_owner" {
  description = "Your GitHub username EXACTLY as GitHub shows it (case matters)"
  type        = string
}

variable "github_repo" {
  description = "GitHub repository name (without the owner)"
  type        = string
  default     = "eks-gitops-cicd"
}

variable "github_branch" {
  description = "Only workflows running on this branch may assume the AWS role"
  type        = string
  default     = "main"
}

variable "create_github_oidc_provider" {
  description = "Set to false if your AWS account ALREADY has the GitHub OIDC provider (only one per account is allowed)"
  type        = bool
  default     = true
}
