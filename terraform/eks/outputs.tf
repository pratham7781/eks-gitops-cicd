# -----------------------------------------------------------------------------
# outputs.tf (eks stack) - printed after apply; scripts read them with
#   terraform output -raw <name>
# -----------------------------------------------------------------------------
output "cluster_name" {
  description = "EKS cluster name"
  value       = module.eks.cluster_name
}

output "cluster_endpoint" {
  description = "Kubernetes API server URL"
  value       = module.eks.cluster_endpoint
}

output "region" {
  description = "AWS region"
  value       = var.aws_region
}

output "vpc_id" {
  description = "VPC ID (the ALB controller and destroy script need it)"
  value       = module.vpc.vpc_id
}

output "aws_lb_controller_role_arn" {
  description = "IAM role used by the AWS Load Balancer Controller (via Pod Identity)"
  value       = module.aws_lb_controller_pod_identity.iam_role_arn
}

output "configure_kubectl" {
  description = "Run this to point kubectl at the new cluster"
  value       = "aws eks update-kubeconfig --region ${var.aws_region} --name ${module.eks.cluster_name}"
}
