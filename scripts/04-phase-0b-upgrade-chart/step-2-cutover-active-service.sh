#!/usr/bin/env bash
# Phase 0b — Step 2: Flip the active Console Service selector v2 → v3.
#
# Applies manifests/console-active-service.yaml with selector:
#   console-version: v3   (standalone Console v3)
#
# CRITICAL: uses `kubectl apply` (full spec replace), NOT `kubectl patch
# --type=merge`. A merge patch leaves prior selector keys in place and
# orphans the v3 pod from the Service — validated failure in reference Run 3.
#
# Endpoint slice propagation is ~2 s. The active Service is the only
# resource that changes here; v2 and v3 pods are untouched.
#
# Prerequisites: step-1-deploy-console-v3.sh must have completed cleanly.
#
# Run: bash scripts/04-phase-0b-upgrade-chart/step-2-cutover-active-service.sh
set -euo pipefail

NAMESPACE="${NAMESPACE:-panda}"
REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
MANIFEST="${REPO_ROOT}/manifests/console-active-service.yaml"

echo "=== Phase 0b — Step 2: Cutover active Service selector v2 → v3 ==="
echo "  Manifest:  ${MANIFEST}"
echo ""

# ── Guard: Console v3 must be ready ──────────────────────────────────────────
if ! kubectl get deployment/redpanda-console-v3 -n "${NAMESPACE}" &>/dev/null; then
  echo "ERROR: Console v3 Deployment not found — run step 1 first."
  exit 1
fi

READY=$(kubectl get deployment/redpanda-console-v3 -n "${NAMESPACE}" \
  -o jsonpath='{.status.readyReplicas}' 2>/dev/null || echo "0")
if [[ "${READY}" -lt 1 ]]; then
  echo "ERROR: Console v3 has no ready replicas — run step 1 first."
  exit 1
fi

# ── Show pre-cutover state ────────────────────────────────────────────────────
echo "--- Pre-cutover active Service selector ---"
kubectl get svc redpanda-console-active -n "${NAMESPACE}" \
  -o jsonpath='{.spec.selector}' 2>/dev/null \
  && echo "" \
  || echo "  (Service does not exist yet — will be created)"
echo ""

# ── Apply active Service (wholesale replace — NOT merge) ─────────────────────
echo "==> Applying active Service (selector → console-version: v3)..."
kubectl apply -f "${MANIFEST}"

# ── Verify endpoint flip ──────────────────────────────────────────────────────
echo ""
echo "==> Waiting for endpoint slice to point at Console v3 pod..."
sleep 3   # endpoint slice propagation is typically < 2 s

V3_POD_IP=$(kubectl get pods -n "${NAMESPACE}" \
  -l console-version=v3 \
  -o jsonpath='{.items[0].status.podIP}' 2>/dev/null || echo "")

ENDPOINT_IPS=$(kubectl get endpoints redpanda-console-active -n "${NAMESPACE}" \
  -o jsonpath='{.subsets[*].addresses[*].ip}' 2>/dev/null || echo "")

echo "    Console v3 pod IP:       ${V3_POD_IP:-unknown}"
echo "    Active Service endpoints: ${ENDPOINT_IPS:-none}"

if [[ -n "${V3_POD_IP}" && "${ENDPOINT_IPS}" == *"${V3_POD_IP}"* ]]; then
  echo "    Endpoint flip confirmed."
else
  echo "    WARNING: endpoint flip not yet confirmed — verify manually before step 3."
fi

echo ""
echo "--- Post-cutover active Service selector ---"
kubectl get svc redpanda-console-active -n "${NAMESPACE}" \
  -o jsonpath='{.spec.selector}' && echo ""

echo ""
echo "=== Step 2 complete. Active Service now routes to Console v3."
echo "    Proceed to step-3-upgrade-cluster.sh"
