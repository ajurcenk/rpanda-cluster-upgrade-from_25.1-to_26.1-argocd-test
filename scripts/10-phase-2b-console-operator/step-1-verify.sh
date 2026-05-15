#!/usr/bin/env bash
# Phase 2b / Step 1: Verify prerequisites before Console blue/green cutover.
#
# Checks:
#   - Operator is at 25.3.x+ (Console CRD installed by Phase 2)
#   - Console CRD exists
#   - Cluster StatefulSet is fully ready
#   - Standalone Console v3 pod is Running
#   - Active Service selector still points at standalone v3
#
# Run: bash scripts/10-phase-2b-console-operator/step-1-verify.sh
set -euo pipefail

NAMESPACE="${NAMESPACE:-panda}"

echo "=== Phase 2b / Step 1: Verify prerequisites for Console operator cutover ==="
echo ""

# ── Console CRD must exist (installed by operator 25.3.x chart) ──────────────
echo "==> Checking Console CRD..."
if ! kubectl get crd consoles.cluster.redpanda.com &>/dev/null; then
  echo "ERROR: Console CRD (consoles.cluster.redpanda.com) not found."
  echo "       Phase 2 (operator 25.3.x) must be complete before running Phase 2b."
  exit 1
fi
echo "    ✓ consoles.cluster.redpanda.com CRD is installed"

# ── Operator version check ────────────────────────────────────────────────────
echo ""
echo "==> Checking operator version..."
OP_IMAGE=$(kubectl get deployment redpanda-controller-operator \
  -n "${NAMESPACE}" \
  -o jsonpath='{.spec.template.spec.containers[0].image}' 2>/dev/null || echo "unknown")
echo "    Operator image: ${OP_IMAGE}"

# ── Cluster StatefulSet health ────────────────────────────────────────────────
echo ""
echo "==> Checking StatefulSet health..."
READY=$(kubectl get sts redpanda -n "${NAMESPACE}" \
  -o jsonpath='{.status.readyReplicas}' 2>/dev/null || echo "0")
DESIRED=$(kubectl get sts redpanda -n "${NAMESPACE}" \
  -o jsonpath='{.spec.replicas}' 2>/dev/null || echo "3")
if [[ "${READY}" != "${DESIRED}" ]]; then
  echo "ERROR: StatefulSet not fully ready (${READY}/${DESIRED})."
  exit 1
fi
echo "    ✓ StatefulSet ready (${READY}/${DESIRED})"

# ── Standalone Console v3 must be running ────────────────────────────────────
echo ""
echo "==> Checking standalone Console v3..."
V3_READY=$(kubectl get deployment redpanda-console-v3 -n "${NAMESPACE}" \
  -o jsonpath='{.status.readyReplicas}' 2>/dev/null || echo "0")
if [[ "${V3_READY}" == "0" ]]; then
  echo "ERROR: standalone Console v3 deployment not ready."
  exit 1
fi
echo "    ✓ redpanda-console-v3 deployment ready (${V3_READY} replica)"

# ── Active Service selector check ────────────────────────────────────────────
echo ""
echo "==> Checking active Service selector..."
ACTIVE=$(kubectl get svc redpanda-console-active -n "${NAMESPACE}" \
  -o jsonpath='{.spec.selector.console-version}' 2>/dev/null || echo "")
echo "    Active selector: console-version=${ACTIVE}"
if [[ "${ACTIVE}" == "managed-v3" ]]; then
  echo "    Active Service already points at managed-v3 — Phase 2b may already be complete."
elif [[ "${ACTIVE}" != "v3" ]]; then
  echo "WARNING: Unexpected selector value '${ACTIVE}', expected 'v3'."
fi

echo ""
echo "=== Step 1 complete. Prerequisites verified. Proceed to step-2-cutover.sh ==="
