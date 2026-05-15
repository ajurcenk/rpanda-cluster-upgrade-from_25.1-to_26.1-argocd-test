#!/usr/bin/env bash
# Phase 5 / Step 2: Pre-upgrade health check.
# All brokers must be healthy and at v25.3.x before proceeding.
#
# Run: bash scripts/09-phase-5-upgrade-broker/step-2-verify-health.sh
set -euo pipefail

NAMESPACE="${NAMESPACE:-panda}"
REDPANDA_POD="${REDPANDA_POD:-redpanda-0}"
EXPECTED_BROKER_TAG="${EXPECTED_BROKER_TAG:-v25.3}"

echo "=== Phase 5 / Step 2: Pre-Upgrade Health Check ==="
echo "  Namespace: ${NAMESPACE}"
echo "  Pod:       ${REDPANDA_POD}"
echo ""

echo "==> Cluster health (rpk cluster health)..."
kubectl exec "${REDPANDA_POD}" -n "${NAMESPACE}" -c redpanda -- \
  rpk cluster health

echo ""
echo "==> Broker list (must be at ${EXPECTED_BROKER_TAG}.x)..."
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
  echo "ERROR: Not all brokers ready (${READY}/${DESIRED}). Resolve before proceeding."
  exit 1
fi

echo ""
echo "==> Verifying broker image is at ${EXPECTED_BROKER_TAG}.x..."
BROKER_IMAGE=$(kubectl get pods -n "${NAMESPACE}" -l app.kubernetes.io/name=redpanda \
  -o jsonpath='{.items[0].spec.containers[0].image}')
echo "  Current broker image: ${BROKER_IMAGE}"
if ! echo "${BROKER_IMAGE}" | grep -q "${EXPECTED_BROKER_TAG}"; then
  echo "ERROR: Expected broker at ${EXPECTED_BROKER_TAG}.x — Phase 3 may not have completed."
  exit 1
fi

echo ""
echo "=== Step 2 complete. Cluster is healthy at ${EXPECTED_BROKER_TAG}.x. Proceed to step-3-backup-cr.sh ==="
