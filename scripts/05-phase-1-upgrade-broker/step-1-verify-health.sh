#!/usr/bin/env bash
# Phase 1 / Step 1: Pre-upgrade health check.
# Verifies all brokers are healthy before bumping the broker image tag.
#
# Run: bash scripts/05-phase-1-upgrade-broker/step-1-verify-health.sh
set -euo pipefail

NAMESPACE="${NAMESPACE:-panda}"
REDPANDA_POD="${REDPANDA_POD:-redpanda-0}"

echo "=== Phase 1 / Step 1: Pre-Upgrade Health Check ==="
echo "  Namespace: ${NAMESPACE}"
echo "  Pod:       ${REDPANDA_POD}"
echo ""

echo "==> Cluster health (rpk cluster health)..."
kubectl exec "${REDPANDA_POD}" -n "${NAMESPACE}" -c redpanda -- \
  rpk cluster health

echo ""
echo "==> Broker list..."
kubectl exec "${REDPANDA_POD}" -n "${NAMESPACE}" -c redpanda -- \
  rpk redpanda admin brokers list

echo ""
echo "==> StatefulSet readiness..."
READY=$(kubectl get sts redpanda -n "${NAMESPACE}" \
  -o jsonpath='{.status.readyReplicas}')
DESIRED=$(kubectl get sts redpanda -n "${NAMESPACE}" \
  -o jsonpath='{.spec.replicas}')
echo "  readyReplicas: ${READY}/${DESIRED}"
if [[ "${READY}" != "${DESIRED}" ]]; then
  echo "ERROR: Not all brokers ready. Resolve before proceeding."
  exit 1
fi

echo ""
echo "=== Step 1 complete. Cluster is healthy. Proceed to step-2-backup-cr.sh ==="
