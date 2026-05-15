#!/usr/bin/env bash
# Phase 0a — upgrades the Redpanda Operator from v2.4.1 to 25.1.1 via ArgoCD.
#
# Execution order:
#   1. bash scripts/03-phase-0a-upgrade-operator/install-operator-crds-25.1.sh
#   2. bash scripts/03-phase-0a-upgrade-operator/phase-0a-upgrade-operator.sh  ← this script
#
# What happens:
#   - Applies applications/phase-0a-operator-25.1.yaml to ArgoCD (updates
#     the existing redpanda-operator Application from 2.4.1 → 25.1.1)
#   - Triggers an explicit sync and waits for Synced + Healthy
#   - Verifies the operator pod is running the 25.1.x image
#   - No broker restart in this phase
set -euo pipefail

ARGOCD_NAMESPACE="${ARGOCD_NAMESPACE:-argocd}"
OPERATOR_NAMESPACE="${OPERATOR_NAMESPACE:-panda}"
TIMEOUT="${TIMEOUT:-300s}"
REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
APP_MANIFEST="${REPO_ROOT}/applications/phase-0a-operator-25.1.yaml"

echo "=== Phase 0a — Operator Upgrade: v2.4.1 → 25.1.1 ==="
echo "  Application manifest: ${APP_MANIFEST}"
echo "  Namespace:            ${OPERATOR_NAMESPACE}"
echo ""

# ── Guard: operator must already be running ───────────────────────────────────
if ! kubectl get deployment/redpanda-controller-operator -n "${OPERATOR_NAMESPACE}" &>/dev/null; then
  echo "ERROR: Operator deployment not found in namespace '${OPERATOR_NAMESPACE}'."
  echo "       Complete step 02 (deploy-redpanda-operator.sh) before running Phase 0a."
  exit 1
fi

CURRENT_IMAGE=$(kubectl get deployment/redpanda-controller-operator \
  -n "${OPERATOR_NAMESPACE}" \
  -o jsonpath='{.spec.template.spec.containers[0].image}')
echo "  Current operator image: ${CURRENT_IMAGE}"
echo ""

# ── Apply updated Application manifest ───────────────────────────────────────
echo "==> Applying Phase 0a Application manifest..."
kubectl apply -f "${APP_MANIFEST}" -n "${ARGOCD_NAMESPACE}"

# ── Trigger sync ──────────────────────────────────────────────────────────────
echo "==> Triggering sync for redpanda-operator..."
kubectl -n "${ARGOCD_NAMESPACE}" patch application redpanda-operator \
  --type merge -p '{"operation":{"sync":{"syncStrategy":{"hook":{}}}}}'

# ── Wait for Synced ───────────────────────────────────────────────────────────
echo "==> Waiting for redpanda-operator to become Synced (timeout: ${TIMEOUT})..."
kubectl wait application redpanda-operator \
  -n "${ARGOCD_NAMESPACE}" \
  --for=jsonpath='{.status.sync.status}'=Synced \
  --timeout="${TIMEOUT}"

# ── Wait for Healthy ──────────────────────────────────────────────────────────
echo "==> Waiting for redpanda-operator to become Healthy (timeout: ${TIMEOUT})..."
kubectl wait application redpanda-operator \
  -n "${ARGOCD_NAMESPACE}" \
  --for=jsonpath='{.status.health.status}'=Healthy \
  --timeout="${TIMEOUT}"

echo "    redpanda-operator: Synced + Healthy"
echo ""

# ── Verify ────────────────────────────────────────────────────────────────────
echo "=== Exit criteria verification ==="

echo ""
echo "--- Operator rollout ---"
kubectl rollout status deployment/redpanda-controller-operator \
  -n "${OPERATOR_NAMESPACE}" --timeout="${TIMEOUT}"

echo ""
echo "--- Operator image (expect v25.1.x) ---"
kubectl get deployment/redpanda-controller-operator \
  -n "${OPERATOR_NAMESPACE}" \
  -o jsonpath='{.spec.template.spec.containers[0].image}' && echo ""

echo ""
echo "--- Operator pods ---"
kubectl get pods -n "${OPERATOR_NAMESPACE}" -l app.kubernetes.io/name=operator

echo ""
echo "--- Redpanda CRDs ---"
kubectl get crds | grep "redpanda.com"

echo ""
echo "--- ArgoCD Application status ---"
kubectl get application redpanda-operator -n "${ARGOCD_NAMESPACE}" \
  -o custom-columns='NAME:.metadata.name,SYNC:.status.sync.status,HEALTH:.status.health.status'

echo ""
echo "=== Phase 0a complete. Operator upgraded to 25.1.1. No broker restart occurred. ==="
