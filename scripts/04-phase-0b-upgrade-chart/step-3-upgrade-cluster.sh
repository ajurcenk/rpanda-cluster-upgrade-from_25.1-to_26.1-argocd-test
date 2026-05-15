#!/usr/bin/env bash
# Phase 0b — Step 3: Apply Phase 0b ArgoCD Application + wait for Synced/Healthy.
#
# Applies applications/phase-0b-redpanda-cluster.yaml, which sources
# manifests/redpanda-cluster-phase-0b.yaml (console.enabled: false, useFlux: false)
# plus console-*.yaml manifests.
#
# Side effect: the chart-shape change (5.10 → 25.1) triggers an incidental
# rolling broker restart as the operator re-renders the StatefulSet pod spec.
# With pdb.maxUnavailable=1 this is ordinal-by-ordinal and clean.
#
# Prerequisites:
#   step-1-deploy-console-v3.sh  — Console v3 healthy
#   step-2-cutover-active-service.sh — active Service pointing at v3
#
# Run: bash scripts/04-phase-0b-upgrade-chart/step-3-upgrade-cluster.sh
set -euo pipefail

ARGOCD_NAMESPACE="${ARGOCD_NAMESPACE:-argocd}"
NAMESPACE="${NAMESPACE:-panda}"
TIMEOUT="${TIMEOUT:-600s}"   # rolling restart needs extra headroom
REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
APP_MANIFEST="${REPO_ROOT}/applications/phase-0b-redpanda-cluster.yaml"

echo "=== Phase 0b — Step 3: Upgrade Redpanda chart 5.10.1 → 25.1.1 ==="
echo "  Application manifest: ${APP_MANIFEST}"
echo "  Timeout:              ${TIMEOUT}"
echo ""

# ── Guard: active Service must be on v3 ──────────────────────────────────────
ACTIVE_SELECTOR=$(kubectl get svc redpanda-console-active -n "${NAMESPACE}" \
  -o jsonpath='{.spec.selector.console-version}' 2>/dev/null || echo "")
if [[ "${ACTIVE_SELECTOR}" != "v3" ]]; then
  echo "ERROR: Active Service selector is '${ACTIVE_SELECTOR}', expected 'v3'."
  echo "       Run step-2-cutover-active-service.sh before proceeding."
  exit 1
fi

# ── Apply updated Application manifest ───────────────────────────────────────
echo "==> Applying Phase 0b Application manifest..."
kubectl apply -f "${APP_MANIFEST}" -n "${ARGOCD_NAMESPACE}"

echo ""
echo "==> Triggering sync for redpanda-cluster..."
kubectl -n "${ARGOCD_NAMESPACE}" patch application redpanda-cluster \
  --type merge -p '{"operation":{"sync":{"syncStrategy":{"hook":{}}}}}'

# ── Wait for Synced ───────────────────────────────────────────────────────────
echo "==> Waiting for redpanda-cluster to become Synced (timeout: ${TIMEOUT})..."
kubectl wait application redpanda-cluster \
  -n "${ARGOCD_NAMESPACE}" \
  --for=jsonpath='{.status.sync.status}'=Synced \
  --timeout="${TIMEOUT}"

# ── Wait for Healthy ──────────────────────────────────────────────────────────
echo "==> Waiting for redpanda-cluster to become Healthy (timeout: ${TIMEOUT})..."
kubectl wait application redpanda-cluster \
  -n "${ARGOCD_NAMESPACE}" \
  --for=jsonpath='{.status.health.status}'=Healthy \
  --timeout="${TIMEOUT}"

echo "    redpanda-cluster: Synced + Healthy"
echo ""

echo "==> Verifying StatefulSet rollout (rolling broker restart)..."
kubectl rollout status statefulset/redpanda -n "${NAMESPACE}" --timeout="${TIMEOUT}"

echo ""
echo "--- ArgoCD Application status ---"
kubectl get applications -n "${ARGOCD_NAMESPACE}" \
  redpanda-operator redpanda-cluster \
  -o custom-columns='NAME:.metadata.name,SYNC:.status.sync.status,HEALTH:.status.health.status'

echo ""
echo "=== Step 3 complete. Chart upgraded to 25.1.1; console.enabled=false."
echo "    Proceed to step-4-verify.sh"
