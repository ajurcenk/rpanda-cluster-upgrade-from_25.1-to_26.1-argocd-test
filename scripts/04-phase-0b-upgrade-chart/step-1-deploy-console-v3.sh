#!/usr/bin/env bash
# Phase 0b — Step 1: Deploy standalone Console v3 alongside the running v2.
#
# Deploys Console v3 into namespace 'panda' WITHOUT touching the existing
# operator-managed Console v2. Both run in parallel until the active Service
# selector is flipped in step 2.
#
# Do NOT proceed to step 2 until this script exits cleanly.
#
# Run: bash scripts/04-phase-0b-upgrade-chart/step-1-deploy-console-v3.sh
set -euo pipefail

NAMESPACE="${NAMESPACE:-panda}"
TIMEOUT="${TIMEOUT:-120s}"
REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
MANIFEST="${REPO_ROOT}/manifests/console-v3-standalone.yaml"
ACTIVE_SVC_MANIFEST="${REPO_ROOT}/manifests/console-active-service.yaml"

echo "=== Phase 0b — Step 1: Deploy standalone Console v3 ==="
echo "  Manifest:  ${MANIFEST}"
echo "  Namespace: ${NAMESPACE}"
echo ""

# ── Guard: console-v3-standalone.yaml must exist ─────────────────────────────
if [[ ! -f "${MANIFEST}" ]]; then
  echo "ERROR: ${MANIFEST} not found."
  echo "       If Phase 2b has already run, the file was moved to templates/."
  echo "       Restore it with: cp templates/console-v3-standalone.yaml manifests/"
  exit 1
fi
echo "    ✓ console-v3-standalone.yaml exists"
echo ""

# ── Guard: cluster must be deployed ──────────────────────────────────────────
if ! kubectl get namespace "${NAMESPACE}" &>/dev/null; then
  echo "ERROR: Namespace '${NAMESPACE}' not found."
  echo "       Complete step 02 (deploy-redpanda-cluster.sh) before Phase 0b."
  exit 1
fi

# ── Guard: console-active-service.yaml must be at Phase 0b state (v3) ────────
MANIFEST_SELECTOR=$(grep "console-version:" "${ACTIVE_SVC_MANIFEST}" | grep -v "#" | awk '{print $2}' | head -1)
if [[ "${MANIFEST_SELECTOR}" != "v3" ]]; then
  echo "ERROR: manifests/console-active-service.yaml selector is '${MANIFEST_SELECTOR}', expected 'v3'."
  echo "       Reset the selector to 'console-version: v3' before running Phase 0b."
  echo "       (If Phase 2b has already run, this file will be at managed-v3 — check upgrade state.)"
  exit 1
fi
echo "    ✓ console-active-service.yaml selector is v3"
echo ""

# ── Deploy standalone Console v3 ─────────────────────────────────────────────
echo "==> Applying Console v3 standalone manifests..."
kubectl apply -f "${MANIFEST}"

echo ""
echo "==> Waiting for Console v3 Deployment to be available (timeout: ${TIMEOUT})..."
kubectl rollout status deployment/redpanda-console-v3 \
  -n "${NAMESPACE}" --timeout="${TIMEOUT}"

# ── Smoke-test v3 health endpoint ─────────────────────────────────────────────
echo ""
echo "==> Smoke-testing Console v3 health endpoint..."
V3_POD=$(kubectl get pods -n "${NAMESPACE}" -l console-version=v3 -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)
kubectl exec -n "${NAMESPACE}" "${V3_POD}" -- wget -qO- http://localhost:8080/admin/health \
  && echo "    Console v3: /admin/health → OK" \
  || echo "    WARNING: health check failed — verify manually before proceeding to step 2"

echo ""
echo "--- Console pods in namespace '${NAMESPACE}' ---"
kubectl get pods -n "${NAMESPACE}" -l app.kubernetes.io/name=console

echo ""
echo "=== Step 1 complete. Console v3 is running alongside v2."
echo "    Proceed to step-2-cutover-active-service.sh"
