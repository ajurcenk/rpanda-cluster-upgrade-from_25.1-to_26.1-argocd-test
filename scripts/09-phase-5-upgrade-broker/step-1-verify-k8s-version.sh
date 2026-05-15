#!/usr/bin/env bash
# Phase 5 / Step 1: Verify Kubernetes version is >= 1.32.x.
# Redpanda 26.1.x requires Kubernetes 1.32+ for the new liveness probe behaviour.
#
# Run: bash scripts/09-phase-5-upgrade-broker/step-1-verify-k8s-version.sh
set -euo pipefail

MIN_MINOR=32

echo "=== Phase 5 / Step 1: Verify Kubernetes Version (must be >= 1.${MIN_MINOR}.x) ==="
echo ""

kubectl version

echo ""
SERVER_MINOR=$(kubectl version -o json 2>/dev/null \
  | python3 -c "import sys,json; v=json.load(sys.stdin)['serverVersion']['minor']; print(v.rstrip('+'))")
echo "Server minor version: ${SERVER_MINOR}"

if [[ "${SERVER_MINOR}" -lt "${MIN_MINOR}" ]]; then
  echo "ERROR: Kubernetes ${SERVER_MINOR} is below minimum required ${MIN_MINOR}."
  echo "       Upgrade the cluster to 1.${MIN_MINOR}+ before proceeding with Phase 5."
  exit 1
fi

echo "PASS  Kubernetes >= 1.${MIN_MINOR} confirmed."
echo ""
echo "=== Step 1 complete. Proceed to step-2-verify-health.sh ==="
