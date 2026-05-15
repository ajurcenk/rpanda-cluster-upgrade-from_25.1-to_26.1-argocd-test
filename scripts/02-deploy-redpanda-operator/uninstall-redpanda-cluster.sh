#!/usr/bin/env bash
# Removes the Redpanda cluster by deleting the ArgoCD Application.
# The finalizer on the Application ensures all cluster resources are pruned first.
#
# Run: bash scripts/02-deploy-redpanda-operator/uninstall-redpanda-cluster.sh
set -euo pipefail

ARGOCD_NAMESPACE="${ARGOCD_NAMESPACE:-argocd}"
TIMEOUT="${TIMEOUT:-300s}"

echo "=== Redpanda Cluster Uninstall ==="
echo ""

if kubectl get application redpanda-cluster -n "${ARGOCD_NAMESPACE}" &>/dev/null; then
  echo "==> Deleting ArgoCD Application: redpanda-cluster"
  kubectl delete application redpanda-cluster -n "${ARGOCD_NAMESPACE}" --timeout="${TIMEOUT}"
  echo "    redpanda-cluster deleted."
else
  echo "    ArgoCD Application 'redpanda-cluster' not found — skipping."
fi

echo ""
echo "==> Verifying all Redpanda pods are gone..."
kubectl wait pods \
  -n panda \
  -l app.kubernetes.io/name=redpanda \
  --for=delete \
  --timeout="${TIMEOUT}" 2>/dev/null || true

echo ""
echo "--- Remaining pods in namespace 'panda' ---"
kubectl get pods -n panda 2>/dev/null || echo "  (namespace does not exist)"

echo ""
echo "=== Redpanda cluster uninstall complete. ==="
