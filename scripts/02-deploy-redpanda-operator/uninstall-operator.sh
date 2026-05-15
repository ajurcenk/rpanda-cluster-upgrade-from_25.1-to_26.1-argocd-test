#!/usr/bin/env bash
# Uninstalls the Redpanda Operator by deleting the ArgoCD Applications,
# then removes the CRDs and the namespace.
#
# Run: bash scripts/02-deploy-redpanda-operator/uninstall-operator.sh
set -euo pipefail

ARGOCD_NAMESPACE="${ARGOCD_NAMESPACE:-argocd}"
OPERATOR_NAMESPACE="${OPERATOR_NAMESPACE:-panda}"
TIMEOUT="${TIMEOUT:-120s}"

delete_argocd_app() {
  local app="$1"
  if kubectl get application "${app}" -n "${ARGOCD_NAMESPACE}" &>/dev/null; then
    echo "==> Deleting ArgoCD Application: ${app}"
    kubectl delete application "${app}" -n "${ARGOCD_NAMESPACE}" --timeout="${TIMEOUT}"
    echo "    ${app} deleted."
  else
    echo "    ArgoCD Application '${app}' not found — skipping."
  fi
  echo ""
}

echo "=== Redpanda Operator Uninstall ==="
echo ""

# Step 1 — Delete ArgoCD Application
delete_argocd_app "redpanda-operator"

# Step 2 — Delete CRDs
echo "==> Removing Redpanda Operator CRDs..."
CRDS=(
  "redpandas.cluster.redpanda.com"
  "schemas.cluster.redpanda.com"
  "topics.cluster.redpanda.com"
  "users.cluster.redpanda.com"
  "clusters.redpanda.vectorized.io"
  "consoles.redpanda.vectorized.io"
  "buckets.source.toolkit.fluxcd.io"
  "gitrepositories.source.toolkit.fluxcd.io"
  "helmcharts.source.toolkit.fluxcd.io"
  "helmreleases.helm.toolkit.fluxcd.io"
  "helmrepositories.source.toolkit.fluxcd.io"
  "ocirepositories.source.toolkit.fluxcd.io"
)
for crd in "${CRDS[@]}"; do
  if kubectl get crd "${crd}" &>/dev/null; then
    kubectl delete crd "${crd}" --timeout="${TIMEOUT}"
    echo "    ✓ ${crd} deleted"
  else
    echo "    - ${crd} not found — skipping"
  fi
done
echo ""

# Step 3 — Delete namespace
if kubectl get namespace "${OPERATOR_NAMESPACE}" &>/dev/null; then
  echo "==> Deleting namespace '${OPERATOR_NAMESPACE}'..."
  kubectl delete namespace "${OPERATOR_NAMESPACE}" --timeout="${TIMEOUT}"
  echo "    Namespace '${OPERATOR_NAMESPACE}' deleted."
else
  echo "    Namespace '${OPERATOR_NAMESPACE}' not found — skipping."
fi

echo ""
echo "=== Redpanda Operator uninstall complete. ==="
