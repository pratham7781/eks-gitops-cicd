# -----------------------------------------------------------------------------
# github-oidc.tf - lets GitHub Actions log in to AWS WITHOUT access keys.
#
# OIDC in simple words: instead of giving GitHub a permanent house key (access
# keys that can leak), AWS trusts GitHub's "ID card" (a signed token GitHub
# creates for each workflow run). AWS checks the card says "repo X, branch main",
# then hands out a temporary visitor pass (credentials valid ~1 hour).
#
# Pieces:
# 1) OIDC provider   = tells AWS "trust ID cards signed by GitHub"
# 2) IAM role        = the visitor pass; trust policy says WHO may get it
# 3) Role policy     = what the pass allows: push images to ONE ECR repo only
# -----------------------------------------------------------------------------

data "aws_caller_identity" "current" {}

# Only ONE GitHub OIDC provider can exist per AWS account. If you created one
# before, set create_github_oidc_provider = false and we just look it up.
resource "aws_iam_openid_connect_provider" "github" {
  count = var.create_github_oidc_provider ? 1 : 0

  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]

  # AWS no longer relies on thumbprints for GitHub, but older provider versions
  # expect values, so we include GitHub's published ones.
  thumbprint_list = [
    "6938fd4d98bab03faadb97b34396831e3780aea1",
    "1c58a3a8518e8759bf075b76b750d4f2df264fcd",
  ]
}

data "aws_iam_openid_connect_provider" "github" {
  count = var.create_github_oidc_provider ? 0 : 1
  url   = "https://token.actions.githubusercontent.com"
}

locals {
  github_oidc_provider_arn = var.create_github_oidc_provider ? aws_iam_openid_connect_provider.github[0].arn : data.aws_iam_openid_connect_provider.github[0].arn
}

# TRUST POLICY = the bouncer's guest list. Only tokens that are
#   (a) meant for AWS STS (aud), AND
#   (b) from YOUR repo on the main branch (sub)
# can assume the role. A fork or another branch is turned away.
data "aws_iam_policy_document" "github_actions_trust" {
  statement {
    sid     = "AllowGitHubActionsOIDC"
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [local.github_oidc_provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values = [
        "repo:${var.github_owner}@158746014/${var.github_repo}@1504064007:ref:refs/heads/${var.github_branch}"
      ]
    }
  }
}

resource "aws_iam_role" "github_actions" {
  name                 = "${var.project_name}-github-actions"
  description          = "Assumed by GitHub Actions via OIDC to push images to ECR"
  assume_role_policy   = data.aws_iam_policy_document.github_actions_trust.json
  max_session_duration = 3600
}

# PERMISSIONS = least privilege. The role can ONLY log in to ECR and push/pull
# images in OUR repository. It cannot touch EKS, S3, EC2 or anything else.
data "aws_iam_policy_document" "github_actions_ecr" {
  # GetAuthorizationToken does not support resource-level restrictions,
  # so AWS requires "*" here. It only returns a login token - harmless alone.
  statement {
    sid       = "GetEcrLoginToken"
    effect    = "Allow"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }

  statement {
    sid    = "PushPullOnlyThisRepository"
    effect = "Allow"

    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:BatchGetImage",
      "ecr:CompleteLayerUpload",
      "ecr:DescribeImages",
      "ecr:DescribeRepositories",
      "ecr:GetDownloadUrlForLayer",
      "ecr:InitiateLayerUpload",
      "ecr:PutImage",
      "ecr:UploadLayerPart",
    ]

    resources = [aws_ecr_repository.app.arn]
  }
}

resource "aws_iam_role_policy" "github_actions_ecr" {
  name   = "ecr-push-flask-app"
  role   = aws_iam_role.github_actions.id
  policy = data.aws_iam_policy_document.github_actions_ecr.json
}
