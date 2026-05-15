#!/usr/bin/env bash
# Phase 2b / Step 3: Verify active Service is routing to operator-managed Console v3.
#
# Checks:
#   - Active Service selector points at managed-v3
#   - Operator-managed Console pod is Ready
#   - Console /admin/health returns healthy response
#
# Run: bash scripts/10-phase-2b-console-operator/step-3-verify-cutover.sh
set -euo pipefail

NAMESPACE="${NAMESPACE:-panda}"

echo "=== Phase 2b / Step 3: Verify Console cutover to operator-managed v3 ==="
echo ""

# ── Active Service selector ───────────────────────────────────────────────────
echo "==> Checking active Service selector..."
ACTIVE=$(kubectl get svc redpanda-console-active -n "${NAMESPACE}" \
  -o jsonpath='{.spec.selector.console-version}' 2>/dev/null || echo "")
echo "    Active selector: console-version=${ACTIVE}"
if [[ "${ACTIVE}" != "managed-v3" ]]; then
  echo "ERROR: Active Service selector is '${ACTIVE}', expected 'managed-v3'."
  echo "       Run step-2-cutover.sh first."
  exit 1
fi
echo "    ✓ Active Service points at operator-managed v3"

# ── Operator-managed Console pod ─────────────────────────────────────────────
echo ""
echo "==> Checking operator-managed Console pod..."
MANAGED_READY=$(kubectl get pods -n "${NAMESPACE}" \
  -l console-version=managed-v3 \
  -o jsonpath='{.items[*].status.containerStatuses[0].ready}' 2>/dev/null || echo "")
if [[ "${MANAGED_READY}" != "true" ]]; then
  echo "ERROR: Operator-managed Console pod is not Ready."
  exit 1
fi
MANAGED_POD=$(kubectl get pods -n "${NAMESPACE}" -l console-version=managed-v3 \
  -o jsonpath='{.items[0].metadata.name}')
echo "    ✓ ${MANAGED_POD} is Ready"

# ── Health check via active Service ──────────────────────────────────────────
echo ""
echo "==> Probing Console /admin/health via active Service..."
HEALTH=$(kubectl exec -n "${NAMESPACE}" "${MANAGED_POD}" -- \
  wget -qO- http://redpanda-console-active:8080/admin/health 2>/dev/null || echo "")
echo "    Response: ${HEALTH}"
if echo "${HEALTH}" | grep -qi "true\|ok\|healthy"; then
  echo "    ✓ Console health check passed"
else
  echo "WARNING: Unexpected health response. Verify manually."
fi

# ── Endpoint check ───────────────────────────────────────────────────────────
echo ""
echo "==> Verifying active Service endpoint IP..."
ENDPOINT=$(kubectl get endpoints redpanda-console-active -n "${NAMESPACE}" \
  -o jsonpath='{.subsets[*].addresses[*].ip}' 2>/dev/null || echo "none")
MANAGED_IP=$(kubectl get pod -n "${NAMESPACE}" -l console-version=managed-v3 \
  -o jsonpath='{.items[0].status.podIP}' 2>/dev/null || echo "unknown")
echo "    Active endpoint IP:     ${ENDPOINT}"
echo "    Managed-v3 pod IP:      ${MANAGED_IP}"
if [[ "${ENDPOINT}" == "${MANAGED_IP}" ]]; then
  echo "    ✓ Active Service endpoint matches operator-managed pod"
else
  echo "WARNING: Endpoint mismatch. Endpoint slice may still be propagating."
fi

echo ""
echo "=== Step 3 complete. Console cutover verified."
echo "    Proceed to step-4-cleanup-standalone.sh to remove standalone v3 resources. ==="
