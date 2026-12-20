#!/usr/bin/env bash
# =============================================================================
# destroy.sh - tears down the EXPENSIVE part (EKS stack) in the SAFE order.
#
# WHY ORDER MATTERS: the ALB was created by a Kubernetes controller, NOT by
# Terraform. Terraform does not know it exists. If you run terraform destroy
# first, the VPC cannot be deleted (the ALB and its security groups are still
# inside it) and destroy hangs/fails for ~20 minutes. So:
#   1) delete the Argo CD Application -> Argo CD deletes our app + Ingress
#   2) the LB controller sees the Ingress is gone -> deletes the ALB
#   3) wait until AWS confirms no load balancers remain in the VPC
#   4) uninstall Helm releases
#   5) terraform destroy the EKS stack (VPC, NAT, cluster, nodes)
# The bootstrap stack (ECR + OIDC role) is KEPT - it costs ~nothing.
# Run from the repo root:   bash scripts/destroy.sh
# =============================================================================
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
REGION="ap-south-1"

VPC_ID="$( (cd terraform/eks && terraform output -raw vpc_id 2>/dev/null | tr -d '\r') || true)"
echo "VPC: ${VPC_ID:-unknown}"

echo "STEP 1/5: deleting Argo CD Application (cascades to Deployment/Service/Ingress)..."
if kubectl get crd applications.argoproj.io >/dev/null 2>&1; then
  kubectl delete -f argocd/application.yaml --ignore-not-found --wait=true --timeout=5m || true
fi

echo "STEP 2/5: deleting any remaining Ingress objects (incl. a manual helm test)..."
kubectl delete ingress --all --all-namespaces --wait=true --timeout=5m || true
helm uninstall flask-app -n flask-app >/dev/null 2>&1 || true

echo "STEP 3/5: waiting for AWS to remove the ALB..."
if [[ -n "$VPC_ID" ]]; then
  for i in $(seq 1 30); do
    COUNT="$(aws elbv2 describe-load-balancers --region "$REGION" \
      --query "length(LoadBalancers[?VpcId=='${VPC_ID}'])" --output text | tr -d '\r')"
    if [[ "$COUNT" == "0" ]]; then
      echo "  no load balancers left in $VPC_ID"
      break
    fi
    echo "  $COUNT load balancer(s) still deleting... ($i/30, checking every 10s)"
    sleep 10
  done
fi

echo "STEP 4/5: uninstalling Helm releases..."
helm uninstall argocd -n argocd --wait >/dev/null 2>&1 || true
helm uninstall metrics-server -n kube-system >/dev/null 2>&1 || true
helm uninstall aws-load-balancer-controller -n kube-system >/dev/null 2>&1 || true

echo "STEP 5/5: terraform destroy of terraform/eks (type 'yes' when asked)..."
(cd terraform/eks && terraform destroy)

echo
echo "Checking for anything still billing..."
bash scripts/check-leftovers.sh
