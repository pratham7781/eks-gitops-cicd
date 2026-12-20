# -----------------------------------------------------------------------------
# outputs.tf (bootstrap stack) - values printed after "terraform apply".
# Read them any time with:  terraform output
# -----------------------------------------------------------------------------
output "aws_account_id" {
  description = "Your 12-digit AWS account ID"
  value       = data.aws_caller_identity.current.account_id
}

output "ecr_repository_url" {
  description = "Full ECR repository URL (account.dkr.ecr.region.amazonaws.com/name)"
  value       = aws_ecr_repository.app.repository_url
}

output "github_actions_role_arn" {
  description = "Paste this into GitHub as the repository VARIABLE named AWS_ROLE_ARN"
  value       = aws_iam_role.github_actions.arn
}
