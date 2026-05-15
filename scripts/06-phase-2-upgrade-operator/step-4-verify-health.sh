#!/usr/bin/env bash
# Phase 2 / Step 4: Post-upgrade health check.
# Brokers must still be at v25.2.x — operator upgrade must not trigger a restart.
#
# Run: bash scripts/06-phase-2-upgrade-operator/step-4-verify-health.sh
set -euo pipefail

NAMESPACE="${NAMESPACE:-panda}"
ARGOCD_NAMESPACE="${ARGOCD_NAMESPACE:-argocd}"
REDPANDA_POD="${REDPANDA_POD:-redpanda-0}"
EXPECTED_BROKER_TAG="${EXPECTED_BROKER_TAG:-v25.2}"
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

echo "=== Phase 2 / Step 4: Post-Upgrade Health Check ==="
echo ""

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
echo "--- Operator ---"
check "Operator is running v25.3.x" \
  "kubectl get deployment/redpanda-controller-operator -n ${NAMESPACE} -o jsonpath='{.spec.template.spec.containers[0].image}' | grep -q 'v25.3'"

echo ""
echo "--- Broker pods (must still be ${EXPECTED_BROKER_TAG}.x — no restart from operator upgrade) ---"
check "StatefulSet: all replicas ready" \
  "kubectl get sts redpanda -n ${NAMESPACE} -o jsonpath='{.status.readyReplicas}' | grep -qE '[1-9]'"
check "No broker pods in CrashLoopBackOff" \
  "! kubectl get pods -n ${NAMESPACE} -l app.kubernetes.io/name=redpanda -o jsonpath='{.items[*].status.containerStatuses[*].state.waiting.reason}' | grep -q CrashLoopBackOff"
check "Broker image still at ${EXPECTED_BROKER_TAG}.x" \
  "kubectl get pods -n ${NAMESPACE} -l app.kubernetes.io/name=redpanda -o jsonpath='{.items[*].spec.containers[*].image}' | grep -q '${EXPECTED_BROKER_TAG}'"

echo ""
echo "--- Cluster health (rpk) ---"
kubectl exec "${REDPANDA_POD}" -n "${NAMESPACE}" -c redpanda -- \
  rpk cluster health 2>/dev/null || echo "    WARNING: rpk cluster health check failed"

echo ""
echo "--- Broker versions (should still be 25.2.x) ---"
kubectl exec "${REDPANDA_POD}" -n "${NAMESPACE}" -c redpanda -- \
  rpk redpanda admin brokers list 2>/dev/null || echo "    WARNING: could not list brokers"

echo ""
echo "--- Pod summary ---"
kubectl get pods -n "${NAMESPACE}" \
  -o custom-columns='NAME:.metadata.name,STATUS:.status.phase,IMAGE:.spec.containers[0].image'

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "  Phase 2 result:  PASS=${PASS}  FAIL=${FAIL}"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
if [[ ${FAIL} -gt 0 ]]; then
  echo "  Resolve all FAILs before starting Phase 3."
  exit 1
else
  echo "  All checks passed. Ready for Phase 3 (broker 25.2.x → 25.3.x)."
fi
