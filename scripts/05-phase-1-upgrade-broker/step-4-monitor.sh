#!/usr/bin/env bash
# Phase 1 / Step 4: Monitor rolling broker restart.
# Watches pod status until all brokers return to Running 2/2.
# Press Ctrl+C when done or wait for the watch to settle.
#
# Run: bash scripts/05-phase-1-upgrade-broker/step-4-monitor.sh
set -euo pipefail

NAMESPACE="${NAMESPACE:-panda}"

echo "=== Phase 1 / Step 4: Monitor Rolling Broker Restart ==="
echo "  Namespace: ${NAMESPACE}"
echo "  Watching pods — press Ctrl+C when all are Running 2/2."
echo ""

kubectl get pods -n "${NAMESPACE}" --watch
