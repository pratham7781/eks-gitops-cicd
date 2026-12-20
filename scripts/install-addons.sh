#!/usr/bin/env bash
# =============================================================================
# install-addons.sh - installs the cluster add-ons with Helm:
#   1) AWS Load Balancer Controller -> turns Ingress objects into AWS ALBs
#   2) metrics-server               -> CPU/memory numbers for kubectl top + HPA
# Reads cluster name / region / VPC ID from the terraform outputs of terraform/eks.
# Run from the repo root AFTER "terraform apply" in terraform/eks:
#   bash scripts/install-addons.sh
# "helm upgrade --install" = install if missing, upgrade if present (safe to re-run).
# =============================================================================
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

tf_out() { (cd terraform/eks && terraform output -raw "$1" | tr -d '\r'); }

CLUSTER_NAME="$(tf_out cluster_name)"
REGION="$(tf_out region)"
VPC_ID="$(tf_out vpc_id)"
echo "Cluster: $CLUSTER_NAME | Region: $REGION | VPC: $VPC_ID"

echo ">> Adding Helm repositories..."
helm repo add eks https://aws.github.io/eks-charts >/dev/null 2>&1 || true
helm repo add metrics-server https://kubernetes-sigs.github.io/metrics-server/ >/dev/null 2>&1 || true
helm repo update

echo ">> Installing AWS Load Balancer Controller..."
helm upgrade --install aws-load-balancer-controller eks/aws-load-balancer-controller \
  --namespace kube-system \
  --values k8s-addons/aws-load-balancer-controller-values.yaml \
  --set clusterName="$CLUSTER_NAME" \
  --set region="$REGION" \
  --set vpcId="$VPC_ID" \
  --wait --timeout 5m

echo ">> Installing metrics-server..."
helm upgrade --install metrics-server metrics-server/metrics-server \
  --namespace kube-system \
  --values k8s-addons/metrics-server-values.yaml \
  --wait --timeout 5m

echo ">> Result:"
kubectl get deployment -n kube-system aws-load-balancer-controller metrics-server
kubectl get ingressclass
echo "Done. 'kubectl top nodes' starts working ~1 minute after metrics-server is ready."
