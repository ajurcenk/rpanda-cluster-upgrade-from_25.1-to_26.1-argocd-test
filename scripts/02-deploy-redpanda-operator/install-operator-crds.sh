#!/usr/bin/env bash
# Installs Redpanda Operator CRDs via kustomize BEFORE triggering the ArgoCD pipeline.
# The CRDs must exist in the cluster before the ArgoCD Application for the Operator is synced.
#
# Mirrors: kubectl kustomize "https://github.com/redpanda-data/redpanda-operator//operator/config/crd?ref=v${INITIAL_OP_HELM}" \
#            | kubectl apply --server-side -f -
#
# Run: bash scripts/02-deploy-redpanda-operator/install-operator-crds.sh
set -euo pipefail

OPERATOR_VERSION="${OPERATOR_VERSION:-2.4.1}"
KUSTOMIZE_URL="https://github.com/redpanda-data/redpanda-operator//operator/config/crd?ref=v${OPERATOR_VERSION}"

EXPECTED_CRDS=(
  "buckets.source.toolkit.fluxcd.io"
  "clusters.redpanda.vectorized.io"
  "consoles.redpanda.vectorized.io"
  "gitrepositories.source.toolkit.fluxcd.io"
  "helmcharts.source.toolkit.fluxcd.io"
  "helmreleases.helm.toolkit.fluxcd.io"
  "helmrepositories.source.toolkit.fluxcd.io"
  "ocirepositories.source.toolkit.fluxcd.io"
  "redpandas.cluster.redpanda.com"
  "schemas.cluster.redpanda.com"
  "topics.cluster.redpanda.com"
  "users.cluster.redpanda.com"
)

echo "=== Redpanda Operator CRD Pre-install ==="
echo "  Operator version: v${OPERATOR_VERSION}"
echo "  Source:           ${KUSTOMIZE_URL}"
echo ""

# ── Check: skip if all CRDs already present ───────────────────────────────────
missing=()
for crd in "${EXPECTED_CRDS[@]}"; do
  if ! kubectl get crd "${crd}" &>/dev/null; then
    missing+=("${crd}")
  fi
done

if [[ ${#missing[@]} -eq 0 ]]; then
  echo "All ${#EXPECTED_CRDS[@]} CRDs already installed — nothing to do."
  echo ""
  kubectl get crds | grep -E "redpanda|fluxcd" || true
  exit 0
fi

echo "Missing CRDs (${#missing[@]}/${#EXPECTED_CRDS[@]}):"
for crd in "${missing[@]}"; do
  echo "  - ${crd}"
done
echo ""

# ── Install ───────────────────────────────────────────────────────────────────
echo "==> Applying CRDs from kustomize..."
kubectl kustomize "${KUSTOMIZE_URL}" | kubectl apply --server-side -f -

# ── Verify ────────────────────────────────────────────────────────────────────
echo ""
echo "==> Verifying all CRDs are established..."
for crd in "${EXPECTED_CRDS[@]}"; do
  kubectl wait crd "${crd}" \
    --for=condition=Established \
    --timeout=60s
  echo "    ✓ ${crd}"
done

echo ""
echo "=== All ${#EXPECTED_CRDS[@]} CRDs installed and established. ArgoCD pipeline is ready. ==="
