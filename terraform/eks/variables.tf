# -----------------------------------------------------------------------------
# variables.tf (eks stack) - inputs. Actual values are in terraform.tfvars.
# -----------------------------------------------------------------------------
variable "aws_region" {
  description = "AWS region"
  type        = string
  default     = "ap-south-1"
}

variable "project_name" {
  description = "Used in tags"
  type        = string
  default     = "eks-gitops-cicd"
}

variable "cluster_name" {
  description = "Name of the EKS cluster"
  type        = string
  default     = "eks-gitops-dev"
}

variable "kubernetes_version" {
  description = "EKS Kubernetes version. MUST be in STANDARD support or you pay 6x more for the control plane"
  type        = string
  default     = "1.35"
}

variable "vpc_cidr" {
  description = "IP range of the new VPC (different from Project 1 so they never clash)"
  type        = string
  default     = "10.20.0.0/16"
}

variable "node_instance_types" {
  description = "EC2 instance types for the managed node group"
  type        = list(string)
  default     = ["t3.medium"]
}

variable "node_min_size" {
  description = "Minimum number of worker nodes"
  type        = number
  default     = 2
}

variable "node_max_size" {
  description = "Maximum number of worker nodes"
  type        = number
  default     = 3
}

variable "node_desired_size" {
  description = "Number of worker nodes to start with"
  type        = number
  default     = 2
}
