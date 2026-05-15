#!/usr/bin/env bash
# Phase 3 / Step 4: Bump broker image tag v25.2.x → v25.3.x via git + ArgoCD.
#
# Updates manifests/redpanda-cluster-phase-3.yaml image.tag, commits to local
# git repo, applies applications/phase-3-redpanda-cluster.yaml, triggers ArgoCD
# sync, and waits for the rolling broker restart to complete.
#
# Prerequisites:
#   step-1-audit-topics.sh  — topics audited, no zero-value retention
#   step-2-verify-health.sh — cluster healthy at v25.2.x
#   step-3-backup-cr.sh     — CR backed up
#
# Run: bash scripts/07-phase-3-upgrade-broker/step-4-upgrade-broker.sh
set -euo pipefail

NAMESPACE="${NAMESPACE:-panda}"
ARGOCD_NAMESPACE="${ARGOCD_NAMESPACE:-argocd}"
TIMEOUT="${TIMEOUT:-600s}"
TARGET_IMAGE="${TARGET_IMAGE:-v25.3.5}"
REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
CR_MANIFEST="${REPO_ROOT}/manifests/redpanda-cluster-phase-3.yaml"
APP_MANIFEST="${REPO_ROOT}/applications/phase-3-redpanda-cluster.yaml"

echo "=== Phase 3 / Step 4: Upgrade Redpanda broker 25.2.x → ${TARGET_IMAGE} ==="
echo "  Manifest: ${CR_MANIFEST}"
echo "  Timeout:  ${TIMEOUT}"
echo ""

# ── Guard: cluster must be healthy ───────────────────────────────────────────
READY=$(kubectl get sts redpanda -n "${NAMESPACE}" \
  -o jsonpath='{.status.readyReplicas}' 2>/dev/null || echo "0")
DESIRED=$(kubectl get sts redpanda -n "${NAMESPACE}" \
  -o jsonpath='{.spec.replicas}' 2>/dev/null || echo "3")
if [[ "${READY}" != "${DESIRED}" ]]; then
  echo "ERROR: StatefulSet not fully ready (${READY}/${DESIRED}). Run step-2 first."
  exit 1
fi

# ── Bump image tag in manifest ────────────────────────────────────────────────
CURRENT_TAG=$(grep "tag:" "${CR_MANIFEST}" | head -1 | awk '{print $2}')
echo "==> Current image tag: ${CURRENT_TAG}"
echo "==> Target image tag:  ${TARGET_IMAGE}"

if [[ "${CURRENT_TAG}" == "${TARGET_IMAGE}" ]]; then
  echo "    Image tag already at ${TARGET_IMAGE} — skipping manifest update."
else
  sed -i "s/tag: ${CURRENT_TAG}/tag: ${TARGET_IMAGE}/" "${CR_MANIFEST}"
  echo "    Updated manifests/redpanda-cluster-phase-3.yaml: ${CURRENT_TAG} → ${TARGET_IMAGE}"
fi

# ── Git commit ────────────────────────────────────────────────────────────────
echo ""
echo "==> Committing to local git repo..."
cd "${REPO_ROOT}"
git add manifests/redpanda-cluster-phase-3.yaml
git diff --cached --stat
git commit -m "phase-3: bump broker image tag ${CURRENT_TAG} → ${TARGET_IMAGE}

Rolling broker restart — one pod at a time (budget.maxUnavailable=1).

Co-Authored-By: Claude Sonnet 4.6 <noreply@anthropic.com>" || echo "    Nothing to commit."

# ── Apply Phase 3 Application + trigger sync ─────────────────────────────────
echo ""
echo "==> Applying Phase 3 Application manifest: applications/phase-3-redpanda-cluster.yaml"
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

echo "    redpanda-cluster: Synced + Healthy"
echo ""
echo "=== Step 4 complete. Broker image updated to ${TARGET_IMAGE}."
echo "    Monitor rolling restart with: step-5-monitor.sh"
echo "    Verify with: step-6-verify.sh ==="
