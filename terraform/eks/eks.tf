# -----------------------------------------------------------------------------
# eks.tf - the Kubernetes cluster, built with terraform-aws-modules/eks/aws v21.
#
# Analogy: EKS is a restaurant.
#   Control plane  = the head chef + order system (AWS runs it; you pay $0.10/hr)
#   Worker nodes   = the kitchen staff (2 x t3.medium EC2 you pay for)
#   Pods           = the dishes being cooked (your Flask containers)
#
# Key settings:
# - endpoint_public_access: kubectl on your laptop can reach the API over the
#   internet (still protected by IAM auth). Production often makes it private.
# - enable_cluster_creator_admin_permissions: the IAM user running terraform
#   becomes cluster admin through an EKS "access entry" (no aws-auth ConfigMap).
# - addons: core plumbing managed by AWS:
#     vpc-cni                -> gives every pod a real VPC IP
#     kube-proxy             -> routes Service traffic on each node
#     coredns                -> DNS inside the cluster (service names -> IPs)
#     eks-pod-identity-agent -> lets pods get IAM permissions (used by the ALB controller)
#   before_compute = true installs them BEFORE nodes start, so nodes join cleanly.
# -----------------------------------------------------------------------------
module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 21.0"

  name               = var.cluster_name
  kubernetes_version = var.kubernetes_version

  endpoint_public_access                   = true
  enable_cluster_creator_admin_permissions = true

  addons = {
    coredns                = {}
    kube-proxy             = {}
    vpc-cni                = { before_compute = true }
    eks-pod-identity-agent = { before_compute = true }
  }

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnets

  # MANAGED NODE GROUP = AWS creates/patches/replaces the EC2 workers for you
  # (an Auto Scaling Group under the hood, like Project 1 - but EKS manages it).
  eks_managed_node_groups = {
    general = {
      ami_type       = "AL2023_x86_64_STANDARD"
      instance_types = var.node_instance_types
      capacity_type  = "ON_DEMAND"

      min_size     = var.node_min_size
      max_size     = var.node_max_size
      desired_size = var.node_desired_size

      labels = {
        workload = "general"
      }
    }
  }
}
