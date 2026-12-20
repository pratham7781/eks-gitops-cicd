# -----------------------------------------------------------------------------
# lb-controller-iam.tf - IAM permissions for the AWS Load Balancer Controller.
#
# The controller is a program running as a pod. When it sees a Kubernetes
# Ingress, it calls AWS APIs to create an Application Load Balancer (ALB).
# To call AWS APIs it needs IAM permissions.
#
# EKS POD IDENTITY (simple words): an "employee ID badge" for ONE specific pod.
# Only the pod using the service account kube-system/aws-load-balancer-controller
# gets this role - not every pod on the node. This is the newer, simpler
# replacement for IRSA (no OIDC trust-policy editing needed).
#
# attach_aws_lb_controller_policy = true -> the module attaches the official
# policy AWS publishes for the controller.
# -----------------------------------------------------------------------------
module "aws_lb_controller_pod_identity" {
  source  = "terraform-aws-modules/eks-pod-identity/aws"
  version = "~> 2.0"

  name = "${var.cluster_name}-aws-lbc"

  attach_aws_lb_controller_policy = true

  associations = {
    this = {
      cluster_name    = module.eks.cluster_name
      namespace       = "kube-system"
      service_account = "aws-load-balancer-controller"
    }
  }
}
