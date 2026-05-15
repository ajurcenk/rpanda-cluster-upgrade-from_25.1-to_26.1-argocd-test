#!/usr/bin/env bash
# Deploys the Redpanda cluster (v25.1.9 / chart 5.10.1) via ArgoCD.
# Prerequisite: deploy-redpanda-operator.sh must have completed successfully.
#
# Run: bash scripts/02-deploy-redpanda-operator/deploy-redpanda-cluster.sh
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
# shellcheck source=../../.env
[ -f "${REPO_ROOT}/.env" ] && source "${REPO_ROOT}/.env"

ARGOCD_NAMESPACE="${ARGOCD_NAMESPACE:-argocd}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TIMEOUT="${TIMEOUT:-300s}"
GIT_REPO_URL="${GIT_REPO_URL:-git://172.18.0.1/cluster-upgrade-from_25.1-to_26.1-test-argocd}"

echo "=== Redpanda Cluster Deploy (via ArgoCD) ==="
echo "  Manifest:  ${SCRIPT_DIR}/argocd-app-redpanda-cluster.yaml"
echo "  Source:    ${GIT_REPO_URL} (manifests/redpanda-cluster.yaml)"
echo "  Image:     v25.1.9 (operator CR-managed)"
echo "  Namespace: panda"
echo ""

# ── Guard: operator must be running ──────────────────────────────────────────
if ! kubectl get deployment/redpanda-controller-operator -n panda &>/dev/null; then
  echo "ERROR: Operator deployment not found in namespace 'panda'."
  echo "       Run deploy-redpanda-operator.sh first."
  exit 1
fi

# ── Apply and sync ────────────────────────────────────────────────────────────
echo "==> Applying Application: redpanda-cluster"
kubectl apply -f "${SCRIPT_DIR}/argocd-app-redpanda-cluster.yaml" -n "${ARGOCD_NAMESPACE}"

echo "==> Syncing redpanda-cluster..."
kubectl -n "${ARGOCD_NAMESPACE}" patch application redpanda-cluster \
  --type merge -p '{"operation":{"sync":{"syncStrategy":{"hook":{}}}}}'

echo "==> Waiting for redpanda-cluster to become Synced (timeout: ${TIMEOUT})..."
kubectl wait application redpanda-cluster \
  -n "${ARGOCD_NAMESPACE}" \
  --for=jsonpath='{.status.sync.status}'=Synced \
  --timeout="${TIMEOUT}"

echo "==> Waiting for redpanda-cluster to become Healthy (timeout: ${TIMEOUT})..."
kubectl wait application redpanda-cluster \
  -n "${ARGOCD_NAMESPACE}" \
  --for=jsonpath='{.status.health.status}'=Healthy \
  --timeout="${TIMEOUT}"

echo "    redpanda-cluster: Synced + Healthy"
echo ""

# ── Verify ────────────────────────────────────────────────────────────────────
echo "=== Verifying Redpanda StatefulSet rollout ==="
kubectl rollout status statefulset/redpanda -n panda --timeout="${TIMEOUT}"

echo ""
echo "--- Redpanda pods ---"
kubectl get pods -n panda -l app.kubernetes.io/name=redpanda

echo ""
echo "--- ArgoCD Application status ---"
kubectl get applications -n "${ARGOCD_NAMESPACE}" \
  redpanda-operator redpanda-cluster \
  -o custom-columns='NAME:.metadata.name,SYNC:.status.sync.status,HEALTH:.status.health.status'

echo ""
echo "=== Redpanda cluster deploy complete. ==="
