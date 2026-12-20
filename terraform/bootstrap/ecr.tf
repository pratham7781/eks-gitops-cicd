# -----------------------------------------------------------------------------
# ecr.tf - Amazon ECR repository = a private "Docker Hub" inside your AWS account.
# CI pushes images here; EKS nodes pull images from here.
#
# image_tag_mutability = IMMUTABLE: once tag "a1b2c3d" exists it can never be
#   overwritten. Like a printed receipt - you cannot secretly change it later,
#   so "tag = git SHA" always means exactly one build.
# scan_on_push: ECR runs its own basic vulnerability scan on every push
#   (a second opinion next to Trivy in CI).
# force_delete: lets "terraform destroy" delete the repo even if it has images.
# -----------------------------------------------------------------------------
resource "aws_ecr_repository" "app" {
  name                 = var.ecr_repo_name
  image_tag_mutability = "IMMUTABLE"
  force_delete         = true

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }
}

# Lifecycle policy = automatic clean-up so old images do not pile up storage costs.
# We keep 15 so "git revert" rollbacks to recent versions always find their image.
resource "aws_ecr_lifecycle_policy" "app" {
  repository = aws_ecr_repository.app.name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Keep only the 15 most recent images"
        selection = {
          tagStatus   = "any"
          countType   = "imageCountMoreThan"
          countNumber = 15
        }
        action = {
          type = "expire"
        }
      }
    ]
  })
}
