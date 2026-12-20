#!/usr/bin/env bash
# =============================================================================
# install-argocd.sh - installs Argo CD with Helm, then registers our app.
# Run from the repo root:   bash scripts/install-argocd.sh
# =============================================================================
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

if grep -q 'pratham7781' argocd/application.yaml; then
  echo "ERROR: run scripts/set-placeholders.sh first (repoURL still has a placeholder)." >&2
  exit 1
fi

echo ">> Installing Argo CD..."
helm repo add argo https://argoproj.github.io/argo-helm >/dev/null 2>&1 || true
helm repo update
helm upgrade --install argocd argo/argo-cd \
  --namespace argocd --create-namespace \
  --values argocd/argocd-values.yaml \
  --wait --timeout 10m

echo ">> Registering the flask-app-dev Application..."
kubectl apply -f argocd/application.yaml

echo
echo "Argo CD admin password:"
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d
echo
echo
echo "Open the UI (leave this running in a SECOND Git Bash window):"
echo "  kubectl port-forward svc/argocd-server -n argocd 8080:80"
echo "Then browse to http://localhost:8080  (user: admin)"
