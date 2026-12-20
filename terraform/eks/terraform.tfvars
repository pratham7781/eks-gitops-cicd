# -----------------------------------------------------------------------------
# terraform.tfvars (eks stack) - your choices for the dev cluster.
# Before Phase 4, confirm the version is in STANDARD support:
#   aws eks describe-cluster-versions --region ap-south-1 --query "clusterVersions[].[clusterVersion,status]" --output table
# -----------------------------------------------------------------------------
cluster_name        = "eks-gitops-dev"
kubernetes_version  = "1.35"
node_instance_types = ["t3.medium"]
node_desired_size   = 2
node_min_size       = 2
node_max_size       = 3
