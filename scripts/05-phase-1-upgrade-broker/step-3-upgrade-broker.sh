#!/usr/bin/env bash
# Phase 1 / Step 3: Bump broker image tag v25.1.9 → v25.2.1 via git + ArgoCD.
#
# Updates manifests/redpanda-cluster-phase-1.yaml image.tag, commits to local
# git repo, applies applications/phase-1-redpanda-cluster.yaml, triggers ArgoCD
# sync, and waits for the rolling broker restart to complete.
#
# Prerequisites:
#   step-1-verify-health.sh — cluster healthy
#   step-2-backup-cr.sh     — CR backed up
#
# Run: bash scripts/05-phase-1-upgrade-broker/step-3-upgrade-broker.sh
set -euo pipefail

NAMESPACE="${NAMESPACE:-panda}"
ARGOCD_NAMESPACE="${ARGOCD_NAMESPACE:-argocd}"
TIMEOUT="${TIMEOUT:-600s}"
TARGET_IMAGE="${TARGET_IMAGE:-v25.2.1}"
REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
CR_MANIFEST="${REPO_ROOT}/manifests/redpanda-cluster-phase-1.yaml"
APP_MANIFEST="${REPO_ROOT}/applications/phase-1-redpanda-cluster.yaml"

echo "=== Phase 1 / Step 3: Upgrade Redpanda broker 25.1.9 → ${TARGET_IMAGE} ==="
echo "  Manifest: ${CR_MANIFEST}"
echo "  Timeout:  ${TIMEOUT}"
echo ""

# ── Guard: cluster must be healthy ───────────────────────────────────────────
READY=$(kubectl get sts redpanda -n "${NAMESPACE}" \
  -o jsonpath='{.status.readyReplicas}' 2>/dev/null || echo "0")
DESIRED=$(kubectl get sts redpanda -n "${NAMESPACE}" \
  -o jsonpath='{.spec.replicas}' 2>/dev/null || echo "3")
if [[ "${READY}" != "${DESIRED}" ]]; then
  echo "ERROR: StatefulSet not fully ready (${READY}/${DESIRED}). Run step-1 first."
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
  echo "    Updated manifests/redpanda-cluster-phase-1.yaml: ${CURRENT_TAG} → ${TARGET_IMAGE}"
fi

# ── Git commit ────────────────────────────────────────────────────────────────
echo ""
echo "==> Committing to local git repo..."
cd "${REPO_ROOT}"
git add manifests/redpanda-cluster-phase-1.yaml
git diff --cached --stat
git commit -m "phase-1: bump broker image tag ${CURRENT_TAG} → ${TARGET_IMAGE}

Rolling broker restart — one pod at a time (budget.maxUnavailable=1).

Co-Authored-By: Claude Sonnet 4.6 <noreply@anthropic.com>" || echo "    Nothing to commit."

# ── Apply Phase 1 Application + trigger sync ─────────────────────────────────
echo ""
echo "==> Applying Phase 1 Application manifest: applications/phase-1-redpanda-cluster.yaml"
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
echo "=== Step 3 complete. Broker image updated to ${TARGET_IMAGE}."
echo "    Monitor rolling restart with: step-4-monitor.sh"
echo "    Verify with: step-5-verify.sh"
