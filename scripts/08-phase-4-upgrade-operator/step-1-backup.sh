#!/usr/bin/env bash
# Phase 4 / Step 1: Backup operator Helm values and Redpanda CR before upgrade.
#
# Run: bash scripts/08-phase-4-upgrade-operator/step-1-backup.sh
set -euo pipefail

NAMESPACE="${NAMESPACE:-panda}"
OPERATOR_RELEASE="${OPERATOR_RELEASE:-redpanda-controller}"
REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
BACKUP_DIR="${REPO_ROOT}/backups"

mkdir -p "${BACKUP_DIR}"

echo "=== Phase 4 / Step 1: Backup Operator Values + Redpanda CR ==="
echo "  Backup dir: ${BACKUP_DIR}"
echo ""

TIMESTAMP=$(date +%Y%m%d-%H%M)

echo "==> Backing up operator Helm values..."
helm get all "${OPERATOR_RELEASE}" -n "${NAMESPACE}" \
  > "${BACKUP_DIR}/operator-values-phase4-${TIMESTAMP}.yaml"
echo "    Saved: operator-values-phase4-${TIMESTAMP}.yaml"

echo ""
echo "==> Backing up Redpanda CR..."
kubectl get redpanda redpanda -n "${NAMESPACE}" -o yaml \
  > "${BACKUP_DIR}/redpanda-cr-phase4-${TIMESTAMP}.yaml"
echo "    Saved: redpanda-cr-phase4-${TIMESTAMP}.yaml"

echo ""
echo "--- Current operator image ---"
kubectl get deployment "${OPERATOR_RELEASE}-operator" -n "${NAMESPACE}" \
  -o jsonpath='{.spec.template.spec.containers[0].image}' && echo ""

echo ""
echo "--- Current broker image ---"
kubectl get pods -n "${NAMESPACE}" -l app.kubernetes.io/name=redpanda \
  -o jsonpath='{.items[0].spec.containers[0].image}' && echo ""

echo ""
echo "=== Step 1 complete. Proceed to step-2-upgrade-operator.sh ==="
