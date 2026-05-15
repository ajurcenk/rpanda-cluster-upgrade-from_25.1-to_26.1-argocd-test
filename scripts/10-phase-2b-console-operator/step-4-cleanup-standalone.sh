#!/usr/bin/env bash
# Phase 2b / Step 4: Delete standalone Console v3 resources.
#
# Removes the standalone v3 Deployment + Service + ConfigMap from the cluster
# and moves console-v3-standalone.yaml out of manifests/ into templates/ so
# ArgoCD no longer tracks it but the file is preserved for re-runs.
#
# Re-run safety: to repeat Phase 0b from scratch, copy
# templates/console-v3-standalone.yaml back to manifests/.
#
# Prerequisites:
#   step-3-verify-cutover.sh — active Service confirmed on managed-v3
#
# Run: bash scripts/10-phase-2b-console-operator/step-4-cleanup-standalone.sh
set -euo pipefail

NAMESPACE="${NAMESPACE:-panda}"
ARGOCD_NAMESPACE="${ARGOCD_NAMESPACE:-argocd}"
REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
STANDALONE_MANIFEST="${REPO_ROOT}/manifests/console-v3-standalone.yaml"
TEMPLATES_DIR="${REPO_ROOT}/templates"

echo "=== Phase 2b / Step 4: Clean up standalone Console v3 resources ==="
echo ""

# ── Guard: active Service must be on managed-v3 ──────────────────────────────
ACTIVE=$(kubectl get svc redpanda-console-active -n "${NAMESPACE}" \
  -o jsonpath='{.spec.selector.console-version}' 2>/dev/null || echo "")
if [[ "${ACTIVE}" != "managed-v3" ]]; then
  echo "ERROR: Active Service selector is '${ACTIVE}', expected 'managed-v3'."
  echo "       Run step-2-cutover.sh and step-3-verify-cutover.sh before cleanup."
  exit 1
fi

# ── Guard: operator-managed pod must be Ready ────────────────────────────────
MANAGED_READY=$(kubectl get pods -n "${NAMESPACE}" \
  -l console-version=managed-v3 \
  -o jsonpath='{.items[*].status.containerStatuses[0].ready}' 2>/dev/null || echo "")
if [[ "${MANAGED_READY}" != "true" ]]; then
  echo "ERROR: Operator-managed Console pod is not Ready. Aborting cleanup."
  exit 1
fi

# ── Delete standalone resources from cluster ─────────────────────────────────
echo "==> Deleting standalone Console v3 resources from cluster..."
kubectl delete -f "${STANDALONE_MANIFEST}" --ignore-not-found
echo "    ✓ Standalone ConfigMap, Deployment, Service deleted"

# ── Move to templates/ (preserve for re-runs, remove from ArgoCD path) ───────
echo ""
echo "==> Moving console-v3-standalone.yaml to templates/ (preserved for re-runs)..."
mkdir -p "${TEMPLATES_DIR}"
cd "${REPO_ROOT}"
git mv manifests/console-v3-standalone.yaml templates/console-v3-standalone.yaml
git diff --cached --stat
git commit -m "phase-2b: move standalone Console v3 manifest to templates/

Standalone v3 Deployment/Service/ConfigMap replaced by operator-managed
Console CR (manifests/console-cr.yaml). Active Service selector is
console-version: managed-v3.

File preserved at templates/console-v3-standalone.yaml — copy back to
manifests/ to re-run Phase 0b from scratch.

Co-Authored-By: Claude Sonnet 4.6 <noreply@anthropic.com>"

echo ""
echo "==> Triggering ArgoCD sync to reflect removed manifest..."
kubectl -n "${ARGOCD_NAMESPACE}" patch application redpanda-cluster \
  --type merge -p '{"operation":{"sync":{"syncStrategy":{"hook":{}}}}}'

echo ""
echo "==> Final resource check..."
echo "--- Operator-managed Console pod ---"
kubectl get pods -n "${NAMESPACE}" -l console-version=managed-v3
echo ""
echo "--- Active Service ---"
kubectl get svc redpanda-console-active -n "${NAMESPACE}"
echo ""
echo "--- Console CR status ---"
kubectl get console redpanda-console -n "${NAMESPACE}" 2>/dev/null || echo "  (Console CR not yet showing status)"

echo ""
echo "=== Phase 2b complete. Console is now operator-managed (managed-v3)."
echo "    Proceed to Phase 3 (step 07 — broker upgrade 25.2.x → 25.3.x). ==="
