#!/usr/bin/env bash
# Phase 2b / Step 2: Deploy Console CR and flip active Service to operator-managed v3.
#
# Two-phase approach to guarantee zero downtime:
#   Phase A — Apply Console CR directly (kubectl), wait for managed-v3 pod Ready.
#             The active Service still points at standalone v3 throughout this wait.
#   Phase B — Flip console-active-service.yaml selector to managed-v3, commit,
#             apply phase-2b application, sync ArgoCD.
#
# This ordering prevents the selfHeal race where ArgoCD applies the selector
# flip before the managed pod is Ready (which would briefly drop all endpoints).
#
# Prerequisites:
#   step-1-verify.sh — Console CRD exists, cluster healthy, standalone v3 running
#
# Run: bash scripts/10-phase-2b-console-operator/step-2-cutover.sh
set -euo pipefail

NAMESPACE="${NAMESPACE:-panda}"
ARGOCD_NAMESPACE="${ARGOCD_NAMESPACE:-argocd}"
TIMEOUT="${TIMEOUT:-300s}"
REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
ACTIVE_SVC_MANIFEST="${REPO_ROOT}/manifests/console-active-service.yaml"
CONSOLE_CR_MANIFEST="${REPO_ROOT}/manifests/console-cr.yaml"
APP_MANIFEST="${REPO_ROOT}/applications/phase-2b-console-operator.yaml"

echo "=== Phase 2b / Step 2: Console blue/green cutover → operator-managed v3 ==="
echo ""

# ── Guard: Console CRD must exist ────────────────────────────────────────────
if ! kubectl get crd consoles.cluster.redpanda.com &>/dev/null; then
  echo "ERROR: Console CRD not found. Run step-1-verify.sh first."
  exit 1
fi

# ── Guard: standalone v3 must still be running ───────────────────────────────
V3_READY=$(kubectl get deployment redpanda-console-v3 -n "${NAMESPACE}" \
  -o jsonpath='{.status.readyReplicas}' 2>/dev/null || echo "0")
if [[ "${V3_READY}" == "0" ]]; then
  echo "ERROR: Standalone Console v3 not ready. Cannot proceed with cutover."
  exit 1
fi

# ── Phase A: Apply Console CR directly, wait for managed pod Ready ────────────
# Apply directly (not via git) so the operator starts reconciling immediately
# while the active Service still points at standalone v3 — zero endpoint gap.
echo "==> [Phase A] Applying Console CR directly to start operator reconciliation..."
kubectl apply -f "${CONSOLE_CR_MANIFEST}" -n "${NAMESPACE}"

echo "==> Waiting for operator-managed Console pod (console-version=managed-v3) to be Ready..."
kubectl wait pod \
  -n "${NAMESPACE}" \
  -l console-version=managed-v3 \
  --for=condition=Ready \
  --timeout="${TIMEOUT}"
echo "    ✓ Operator-managed Console pod is Ready — standalone v3 still serving traffic"

# ── Phase B: Flip selector, commit, sync ─────────────────────────────────────
# Now that managed-v3 pod is Ready, flip the selector. The endpoint slice
# propagates in ~2s; standalone v3 handles any in-flight requests until then.
# Both seds are idempotent — s/v3/managed-v3 won't re-match managed-v3.
echo ""
echo "==> [Phase B] Flipping console-active-service.yaml selector to managed-v3..."
sed -i "s/console-version: v3/console-version: managed-v3/g" "${ACTIVE_SVC_MANIFEST}"
sed -i "s/upgrade.redpanda.com\/active: v3/upgrade.redpanda.com\/active: managed-v3/" "${ACTIVE_SVC_MANIFEST}"
CURRENT_SELECTOR=$(grep "console-version:" "${ACTIVE_SVC_MANIFEST}" | grep -v "#" | awk '{print $2}' | head -1)
echo "    Selector: console-version=${CURRENT_SELECTOR}"

# ── Git commit ────────────────────────────────────────────────────────────────
echo ""
echo "==> Committing Console CR + active Service flip (atomic commit)..."
cd "${REPO_ROOT}"
git add "${CONSOLE_CR_MANIFEST}" "${ACTIVE_SVC_MANIFEST}"
git diff --cached --stat
git commit -m "phase-2b: deploy Console CR, flip active Service to managed-v3

Operator-managed Console v3 takes over from standalone v3.
Active Service selector: console-version: v3 → managed-v3.
Standalone v3 resources remain until step-4-cleanup-standalone.sh.

Co-Authored-By: Claude Sonnet 4.6 <noreply@anthropic.com>" || echo "    Nothing to commit."

# ── Apply Phase 2b Application + sync ────────────────────────────────────────
echo ""
echo "==> Applying Phase 2b Application manifest..."
kubectl apply -f "${APP_MANIFEST}" -n "${ARGOCD_NAMESPACE}"

echo ""
echo "==> Triggering ArgoCD sync for redpanda-cluster..."
kubectl -n "${ARGOCD_NAMESPACE}" patch application redpanda-cluster \
  --type merge -p '{"operation":{"sync":{"syncStrategy":{"hook":{}}}}}'

echo "==> Waiting for redpanda-cluster to become Synced (timeout: ${TIMEOUT})..."
kubectl wait application redpanda-cluster \
  -n "${ARGOCD_NAMESPACE}" \
  --for=jsonpath='{.status.sync.status}'=Synced \
  --timeout="${TIMEOUT}"

echo "==> Waiting for redpanda-cluster to become Healthy (timeout: ${TIMEOUT})..."
kubectl wait application redpanda-cluster \
  -n "${ARGOCD_NAMESPACE}" \
  --for=jsonpath='{.status.health.status}'=Healthy \
  --timeout="${TIMEOUT}"

echo "    ✓ redpanda-cluster: Synced + Healthy"

echo ""
echo "=== Step 2 complete. Active Service now points at operator-managed Console v3."
echo "    Verify with: step-3-verify-cutover.sh"
echo "    Then clean up standalone with: step-4-cleanup-standalone.sh ==="
