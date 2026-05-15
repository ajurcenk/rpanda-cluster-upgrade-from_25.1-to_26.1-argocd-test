#!/usr/bin/env bash
# Deploys the Redpanda Operator (v2.4.1) via ArgoCD.
# Prerequisite: run install-operator-crds.sh first to install CRDs manually.
#
# Run: bash scripts/02-deploy-redpanda-operator/deploy-redpanda-operator.sh
set -euo pipefail

ARGOCD_NAMESPACE="${ARGOCD_NAMESPACE:-argocd}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TIMEOUT="${TIMEOUT:-180s}"

apply_and_sync() {
  local manifest="$1"
  local app_name="$2"

  echo "==> Applying Application: ${app_name}"
  kubectl apply -f "${manifest}" -n "${ARGOCD_NAMESPACE}"

  echo "==> Syncing ${app_name}..."
  kubectl -n "${ARGOCD_NAMESPACE}" patch application "${app_name}" \
    --type merge -p '{"operation":{"sync":{"syncStrategy":{"hook":{}}}}}'

  echo "==> Waiting for ${app_name} to become Synced + Healthy (timeout: ${TIMEOUT})..."
  kubectl wait application "${app_name}" \
    -n "${ARGOCD_NAMESPACE}" \
    --for=jsonpath='{.status.sync.status}'=Synced \
    --timeout="${TIMEOUT}"
  kubectl wait application "${app_name}" \
    -n "${ARGOCD_NAMESPACE}" \
    --for=jsonpath='{.status.health.status}'=Healthy \
    --timeout="${TIMEOUT}"

  echo "    ${app_name}: Synced + Healthy"
  echo ""
}

echo "=== Redpanda Operator Deploy (via ArgoCD) ==="
echo "  Operator manifest:  ${SCRIPT_DIR}/argocd-app-redpanda-operator.yaml"
echo ""

apply_and_sync \
  "${SCRIPT_DIR}/argocd-app-redpanda-operator.yaml" \
  "redpanda-operator"

echo "=== Verifying Operator rollout in namespace 'panda' ==="
kubectl rollout status deployment/redpanda-controller-operator \
  -n panda --timeout="${TIMEOUT}"

echo ""
echo "--- Operator image ---"
kubectl get deployment/redpanda-controller-operator -n panda \
  -o jsonpath='{.spec.template.spec.containers[0].image}' && echo ""

echo ""
echo "--- ArgoCD Application status ---"
kubectl get applications -n "${ARGOCD_NAMESPACE}" \
  redpanda-operator \
  -o custom-columns='NAME:.metadata.name,SYNC:.status.sync.status,HEALTH:.status.health.status'

echo ""
echo "=== Redpanda Operator deploy complete. ==="
