# -----------------------------------------------------------------------------
# vpc.tf - the network for the cluster, built with the OFFICIAL community module
# terraform-aws-modules/vpc/aws (in Project 1 you wrote your own VPC module;
# here you show you can also use and configure battle-tested public modules).
#
# Layout (2 AZs):
#   public subnets  (/24) -> the internet-facing ALB + the NAT Gateway live here
#   private subnets (/20) -> worker nodes + pods live here (no public IPs)
# /20 private subnets are big on purpose: with the AWS VPC CNI every POD gets
# its own real VPC IP address, so pods eat IPs quickly.
#
# Subnet TAGS are how Kubernetes finds the right subnets:
#   kubernetes.io/role/elb = 1          -> "put internet-facing load balancers here"
#   kubernetes.io/role/internal-elb = 1 -> "put internal load balancers here"
# Without these tags the AWS Load Balancer Controller cannot create the ALB.
# -----------------------------------------------------------------------------
data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  # first 2 AZs in Mumbai, e.g. ap-south-1a and ap-south-1b
  azs = slice(data.aws_availability_zones.available.names, 0, 2)
}

module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 6.0"

  name = "${var.cluster_name}-vpc"
  cidr = var.vpc_cidr
  azs  = local.azs

  # 10.20.0.0/20, 10.20.16.0/20 (private)  |  10.20.48.0/24, 10.20.49.0/24 (public)
  private_subnets = [for i in range(length(local.azs)) : cidrsubnet(var.vpc_cidr, 4, i)]
  public_subnets  = [for i in range(length(local.azs)) : cidrsubnet(var.vpc_cidr, 8, i + 48)]

  # ONE NAT Gateway (not one per AZ) to save money in dev.
  # Production would use one per AZ so losing an AZ does not cut internet access.
  enable_nat_gateway   = true
  single_nat_gateway   = true
  enable_dns_hostnames = true
  enable_dns_support   = true

  public_subnet_tags = {
    "kubernetes.io/role/elb" = 1
  }

  private_subnet_tags = {
    "kubernetes.io/role/internal-elb" = 1
  }
}
