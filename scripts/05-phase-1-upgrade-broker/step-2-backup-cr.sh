#!/usr/bin/env bash
# Phase 1 / Step 2: Backup Redpanda CR before broker upgrade.
#
# Run: bash scripts/05-phase-1-upgrade-broker/step-2-backup-cr.sh
set -euo pipefail

NAMESPACE="${NAMESPACE:-panda}"
REDPANDA_RELEASE="${REDPANDA_RELEASE:-redpanda}"
REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
BACKUP_DIR="${REPO_ROOT}/backups"

mkdir -p "${BACKUP_DIR}"

echo "=== Phase 1 / Step 2: Backup Redpanda CR ==="
echo "  Backup dir: ${BACKUP_DIR}"
echo ""

BACKUP_FILE="${BACKUP_DIR}/redpanda-cr-phase1-$(date +%Y%m%d-%H%M).yaml"

echo "==> Exporting current Redpanda CR..."
kubectl get redpanda "${REDPANDA_RELEASE}" -n "${NAMESPACE}" -o yaml > "${BACKUP_FILE}"

echo "    Backup saved: ${BACKUP_FILE}"
echo ""
echo "--- Backed up image tag ---"
grep "tag:" "${BACKUP_FILE}" | head -3

echo ""
echo "=== Step 2 complete. Proceed to step-3-upgrade-broker.sh ==="
