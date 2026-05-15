#!/usr/bin/env bash
# Test: Deploy Redpanda Operator v25.1.3 directly via ArgoCD.
#
# Run: bash scripts/test-deploy-operator-25.1.3/deploy.sh
set -euo pipefail

ARGOCD_NAMESPACE="${ARGOCD_NAMESPACE:-argocd}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TIMEOUT="${TIMEOUT:-180s}"

echo "=== Test: Deploy Redpanda Operator v25.1.3 ==="
echo ""

echo "==> Applying Application..."
kubectl apply -f "${SCRIPT_DIR}/argocd-app-operator-25.1.3.yaml" -n "${ARGOCD_NAMESPACE}"

echo "==> Triggering sync..."
kubectl -n "${ARGOCD_NAMESPACE}" patch application redpanda-operator \
  --type merge -p '{"operation":{"sync":{"syncStrategy":{"hook":{}}}}}'

echo "==> Waiting for Synced (timeout: ${TIMEOUT})..."
kubectl wait application redpanda-operator \
  -n "${ARGOCD_NAMESPACE}" \
  --for=jsonpath='{.status.sync.status}'=Synced \
  --timeout="${TIMEOUT}"

echo "==> Waiting for Healthy (timeout: ${TIMEOUT})..."
kubectl wait application redpanda-operator \
  -n "${ARGOCD_NAMESPACE}" \
  --for=jsonpath='{.status.health.status}'=Healthy \
  --timeout="${TIMEOUT}"

echo ""
echo "==> Verifying operator rollout..."
kubectl rollout status deployment/redpanda-controller-operator -n panda --timeout="${TIMEOUT}"

echo ""
echo "--- Operator image ---"
kubectl get deployment/redpanda-controller-operator -n panda \
  -o jsonpath='{.spec.template.spec.containers[0].image}' && echo ""

echo ""
echo "--- ArgoCD Application status ---"
kubectl get application redpanda-operator -n "${ARGOCD_NAMESPACE}" \
  -o custom-columns='NAME:.metadata.name,SYNC:.status.sync.status,HEALTH:.status.health.status'

echo ""
echo "=== Operator v25.1.3 deployed. ==="
