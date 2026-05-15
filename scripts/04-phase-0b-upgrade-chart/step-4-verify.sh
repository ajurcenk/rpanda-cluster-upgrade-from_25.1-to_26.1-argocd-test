#!/usr/bin/env bash
# Phase 0b — Step 4: Exit criteria verification.
#
# Checks all exit criteria from the reference project before Phase 1 starts.
# Any FAIL below must be resolved before proceeding.
#
# Run: bash scripts/04-phase-0b-upgrade-chart/step-4-verify.sh
set -euo pipefail

NAMESPACE="${NAMESPACE:-panda}"
ARGOCD_NAMESPACE="${ARGOCD_NAMESPACE:-argocd}"
PASS=0
FAIL=0

check() {
  local label="$1"; shift
  if eval "$@" &>/dev/null; then
    echo "    PASS  ${label}"
    ((PASS++)) || true
  else
    echo "    FAIL  ${label}"
    ((FAIL++)) || true
  fi
}

echo "=== Phase 0b — Exit criteria verification ==="
echo ""

# ── ArgoCD Application ────────────────────────────────────────────────────────
echo "--- ArgoCD Applications ---"
check "redpanda-operator: Synced" \
  "kubectl get application redpanda-operator -n ${ARGOCD_NAMESPACE} -o jsonpath='{.status.sync.status}' | grep -q Synced"
check "redpanda-operator: Healthy" \
  "kubectl get application redpanda-operator -n ${ARGOCD_NAMESPACE} -o jsonpath='{.status.health.status}' | grep -q Healthy"
check "redpanda-cluster: Synced" \
  "kubectl get application redpanda-cluster -n ${ARGOCD_NAMESPACE} -o jsonpath='{.status.sync.status}' | grep -q Synced"
check "redpanda-cluster: Healthy" \
  "kubectl get application redpanda-cluster -n ${ARGOCD_NAMESPACE} -o jsonpath='{.status.health.status}' | grep -q Healthy"

echo ""
echo "--- Redpanda broker ---"
check "StatefulSet redpanda: all replicas ready" \
  "kubectl get sts redpanda -n ${NAMESPACE} -o jsonpath='{.status.readyReplicas}' | grep -qE '[1-9]'"
check "No broker pods in CrashLoopBackOff" \
  "! kubectl get pods -n ${NAMESPACE} -l app.kubernetes.io/name=redpanda -o jsonpath='{.items[*].status.containerStatuses[*].state.waiting.reason}' | grep -q CrashLoopBackOff"

echo ""
echo "--- Console ---"
check "Console v2 Deployment is gone (operator GC'd it)" \
  "! kubectl get deployment/redpanda-console -n ${NAMESPACE}"
check "Console v3 Deployment is running" \
  "kubectl get deployment/redpanda-console-v3 -n ${NAMESPACE} -o jsonpath='{.status.readyReplicas}' | grep -qE '[1-9]'"
check "Active Service selector points at v3" \
  "kubectl get svc redpanda-console-active -n ${NAMESPACE} -o jsonpath='{.spec.selector.console-version}' | grep -q 'v3'"
check "Console v3 pod image is v3.x" \
  "kubectl get pods -n ${NAMESPACE} -l console-version=v3 -o jsonpath='{.items[0].spec.containers[0].image}' | grep -q 'console:v3'"

echo ""
echo "--- Console v3 health endpoint ---"
V3_POD=$(kubectl get pods -n "${NAMESPACE}" -l console-version=v3 -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)
HEALTH=$(kubectl exec -n "${NAMESPACE}" "${V3_POD}" -- \
  wget -qO- http://localhost:8080/admin/health 2>/dev/null \
  || echo "FAILED")
if echo "${HEALTH}" | grep -qi "ok\|healthy\|true"; then
  echo "    PASS  Console v3 /admin/health → ${HEALTH}"
  ((PASS++)) || true
else
  echo "    FAIL  Console v3 /admin/health unreachable or unhealthy"
  ((FAIL++)) || true
fi

echo ""
echo "--- Current state summary ---"
kubectl get pods -n "${NAMESPACE}" \
  -o custom-columns='NAME:.metadata.name,STATUS:.status.phase,IMAGE:.spec.containers[0].image' \
  2>/dev/null | head -20

echo ""
echo "--- Active Service selector ---"
kubectl get svc redpanda-console-active -n "${NAMESPACE}" \
  -o jsonpath='{.spec.selector}' 2>/dev/null && echo ""

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "  Phase 0b result:  PASS=${PASS}  FAIL=${FAIL}"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
if [[ ${FAIL} -gt 0 ]]; then
  echo "  Resolve all FAILs before starting Phase 1."
  exit 1
else
  echo "  All checks passed. Ready for Phase 1 (broker 25.1.9 → 25.2.x)."
fi
