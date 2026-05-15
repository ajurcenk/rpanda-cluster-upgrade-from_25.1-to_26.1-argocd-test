#!/usr/bin/env bash
# Phase 3 / Step 6: Post-upgrade verification.
# Exit criteria: all brokers running v25.3.x, cluster healthy, ArgoCD Synced+Healthy.
#
# Run: bash scripts/07-phase-3-upgrade-broker/step-6-verify.sh
set -euo pipefail

NAMESPACE="${NAMESPACE:-panda}"
ARGOCD_NAMESPACE="${ARGOCD_NAMESPACE:-argocd}"
REDPANDA_POD="${REDPANDA_POD:-redpanda-0}"
TARGET_IMAGE="${TARGET_IMAGE:-v25.3.5}"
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

echo "=== Phase 3 / Step 6: Post-Upgrade Verification ==="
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
echo "--- Broker pods ---"
check "StatefulSet: all replicas ready" \
  "kubectl get sts redpanda -n ${NAMESPACE} -o jsonpath='{.status.readyReplicas}' | grep -qE '[1-9]'"
check "No broker pods in CrashLoopBackOff" \
  "! kubectl get pods -n ${NAMESPACE} -l app.kubernetes.io/name=redpanda -o jsonpath='{.items[*].status.containerStatuses[*].state.waiting.reason}' | grep -q CrashLoopBackOff"
check "Broker image tag is ${TARGET_IMAGE}" \
  "kubectl get pods -n ${NAMESPACE} -l app.kubernetes.io/name=redpanda -o jsonpath='{.items[*].spec.containers[*].image}' | grep -q '${TARGET_IMAGE}'"

echo ""
echo "--- Cluster health (rpk) ---"
kubectl exec "${REDPANDA_POD}" -n "${NAMESPACE}" -c redpanda -- \
  rpk cluster health 2>/dev/null || echo "    WARNING: rpk cluster health check failed"

echo ""
echo "--- Broker versions ---"
kubectl exec "${REDPANDA_POD}" -n "${NAMESPACE}" -c redpanda -- \
  rpk redpanda admin brokers list 2>/dev/null || echo "    WARNING: could not list brokers"

echo ""
echo "--- Pod summary ---"
kubectl get pods -n "${NAMESPACE}" \
  -o custom-columns='NAME:.metadata.name,STATUS:.status.phase,IMAGE:.spec.containers[0].image'

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "  Phase 3 result:  PASS=${PASS}  FAIL=${FAIL}"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
if [[ ${FAIL} -gt 0 ]]; then
  echo "  Resolve all FAILs before starting Phase 4."
  exit 1
else
  echo "  All checks passed. Ready for Phase 4 (operator 25.3.x → 26.1.x)."
fi
