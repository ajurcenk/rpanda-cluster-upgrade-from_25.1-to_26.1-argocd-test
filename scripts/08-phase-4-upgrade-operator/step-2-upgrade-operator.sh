#!/usr/bin/env bash
# Phase 4 / Step 2: Upgrade Redpanda Operator 25.3.x → 26.1.3 via ArgoCD.
#
# Applies applications/phase-4-operator-26.1.yaml, triggers sync, and waits
# for the operator deployment to roll out. No broker restart occurs.
#
# Prerequisites:
#   step-1-backup.sh — operator values and CR backed up
#
# Run: bash scripts/08-phase-4-upgrade-operator/step-2-upgrade-operator.sh
set -euo pipefail

NAMESPACE="${NAMESPACE:-panda}"
ARGOCD_NAMESPACE="${ARGOCD_NAMESPACE:-argocd}"
TIMEOUT="${TIMEOUT:-300s}"
REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
APP_MANIFEST="${REPO_ROOT}/applications/phase-4-operator-26.1.yaml"

echo "=== Phase 4 / Step 2: Upgrade Operator 25.3.x → 26.1.3 ==="
echo "  Application manifest: ${APP_MANIFEST}"
echo "  Timeout:              ${TIMEOUT}"
echo ""

echo "==> Applying Phase 4 operator Application manifest..."
kubectl apply -f "${APP_MANIFEST}" -n "${ARGOCD_NAMESPACE}"

echo ""
echo "==> Triggering sync for redpanda-operator..."
kubectl -n "${ARGOCD_NAMESPACE}" patch application redpanda-operator \
  --type merge -p '{"operation":{"sync":{"syncStrategy":{"hook":{}}}}}'

echo "==> Waiting for redpanda-operator to become Synced (timeout: ${TIMEOUT})..."
kubectl wait application redpanda-operator \
  -n "${ARGOCD_NAMESPACE}" \
  --for=jsonpath='{.status.sync.status}'=Synced \
  --timeout="${TIMEOUT}"

echo "==> Waiting for redpanda-operator to become Healthy (timeout: ${TIMEOUT})..."
kubectl wait application redpanda-operator \
  -n "${ARGOCD_NAMESPACE}" \
  --for=jsonpath='{.status.health.status}'=Healthy \
  --timeout="${TIMEOUT}"

echo "    redpanda-operator: Synced + Healthy"
echo ""

echo "==> Verifying operator rollout..."
kubectl rollout status deployment/redpanda-controller-operator \
  -n "${NAMESPACE}" --timeout="${TIMEOUT}"

echo ""
echo "--- Operator image (expect v26.1.x) ---"
kubectl get deployment/redpanda-controller-operator -n "${NAMESPACE}" \
  -o jsonpath='{.spec.template.spec.containers[0].image}' && echo ""

echo ""
echo "=== Step 2 complete. Operator upgraded to 26.1.3. No broker restart occurred."
echo "    Proceed to step-3-verify-operator.sh ==="
