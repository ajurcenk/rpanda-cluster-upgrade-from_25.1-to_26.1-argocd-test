#!/usr/bin/env bash
# Phase 5 / Step 6: Monitor rolling broker restart.
# Watches pod status until all brokers return to Running 2/2.
# Press Ctrl+C when done or wait for the watch to settle.
#
# Run: bash scripts/09-phase-5-upgrade-broker/step-6-monitor.sh
set -euo pipefail

NAMESPACE="${NAMESPACE:-panda}"

echo "=== Phase 5 / Step 6: Monitor Rolling Broker Restart (25.3.x → 26.1.x) ==="
echo "  Namespace: ${NAMESPACE}"
echo "  Watching pods — press Ctrl+C when all are Running 2/2."
echo ""

kubectl get pods -n "${NAMESPACE}" --watch
