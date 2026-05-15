#!/usr/bin/env bash
# Phase 5 / Step 4: Remove livenessProbe from redpanda container before 26.1.x upgrade.
#
# The 26.1.x broker takes longer to start the admin API during rolling restarts.
# Without this patch, the liveness probe kills the container before it is ready,
# causing a restart loop that blocks the rolling upgrade.
#
# This patch is applied BEFORE bumping the image tag so brokers are not killed
# mid-upgrade. The operator will restore the probe on its next full reconcile
# once all brokers are running 26.1.x.
#
# Sourced from: scripts/phase-5/step-5.5.1-patch-remove-liveness-probe.sh
#               (redpanda-operator-upgrade-2.4x-26.1.x-aks reference project)
#
# Run: bash scripts/09-phase-5-upgrade-broker/step-4-patch-liveness-probe.sh
set -euo pipefail

NAMESPACE="${NAMESPACE:-panda}"
REDPANDA_RELEASE="${REDPANDA_RELEASE:-redpanda}"

echo "=== Phase 5 / Step 4: Remove livenessProbe from redpanda container ==="
echo "  StatefulSet: ${REDPANDA_RELEASE}"
echo "  Namespace:   ${NAMESPACE}"
echo ""

echo "--- Current livenessProbe ---"
PROBE=$(kubectl get statefulset "${REDPANDA_RELEASE}" -n "${NAMESPACE}" \
  -o jsonpath='{.spec.template.spec.containers[?(@.name=="redpanda")].livenessProbe}' 2>/dev/null)
if [[ -z "${PROBE}" ]]; then
  echo "  (no livenessProbe present — nothing to remove)"
  echo ""
  echo "=== Step 4 complete. Proceed to step-5-upgrade-broker.sh ==="
  exit 0
fi
echo "  ${PROBE}"

echo ""
echo "==> Removing livenessProbe via strategic merge patch..."
kubectl patch statefulset "${REDPANDA_RELEASE}" -n "${NAMESPACE}" \
  --type strategic \
  -p '{"spec":{"template":{"spec":{"containers":[{"name":"redpanda","livenessProbe":null}]}}}}'

echo ""
echo "--- After patch ---"
PROBE_AFTER=$(kubectl get statefulset "${REDPANDA_RELEASE}" -n "${NAMESPACE}" \
  -o jsonpath='{.spec.template.spec.containers[?(@.name=="redpanda")].livenessProbe}' 2>/dev/null)
if [[ -z "${PROBE_AFTER}" ]]; then
  echo "  PASS  livenessProbe successfully removed."
else
  echo "  FAIL  livenessProbe still present: ${PROBE_AFTER}"
  exit 1
fi

echo ""
echo "=== Step 4 complete. livenessProbe removed. Proceed to step-5-upgrade-broker.sh ==="
