#!/usr/bin/env bash
# Phase 3 / Step 1: Audit topics for zero-value retention before broker upgrade.
#
# Zero-value retention (retention.ms=0 or retention.bytes=0) can cause data loss
# after upgrading to 25.3.x — identify and fix before proceeding.
#
# Run: bash scripts/07-phase-3-upgrade-broker/step-1-audit-topics.sh
set -euo pipefail

NAMESPACE="${NAMESPACE:-panda}"
REDPANDA_POD="${REDPANDA_POD:-redpanda-0}"

echo "=== Phase 3 / Step 1: Topic Audit (zero-value retention check) ==="
echo "  Pod: ${REDPANDA_POD}  Namespace: ${NAMESPACE}"
echo ""

echo "--- All topics ---"
kubectl exec "${REDPANDA_POD}" -n "${NAMESPACE}" -c redpanda -- \
  rpk topic list

echo ""
echo "--- Retention config per topic ---"
echo "  (inspect retention.ms and retention.bytes for zero values)"
TOPICS=$(kubectl exec "${REDPANDA_POD}" -n "${NAMESPACE}" -c redpanda -- \
  rpk topic list --no-headers 2>/dev/null | awk '{print $1}' || true)

if [[ -z "${TOPICS}" ]]; then
  echo "  No user topics found."
else
  for topic in ${TOPICS}; do
    echo ""
    echo "  Topic: ${topic}"
    kubectl exec "${REDPANDA_POD}" -n "${NAMESPACE}" -c redpanda -- \
      rpk topic describe "${topic}" -c 2>/dev/null \
      | grep -E "retention|segment" || echo "    (no retention config overrides)"
  done
fi

echo ""
echo "=== Step 1 complete."
echo "    Review any retention.ms=0 or retention.bytes=0 — these can cause data loss."
echo "    Proceed to step-2-verify-health.sh ==="
