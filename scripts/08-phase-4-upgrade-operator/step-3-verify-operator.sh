#!/usr/bin/env bash
# Phase 4 / Step 3: Verify operator version and CRD state after upgrade to 26.1.x.
#
# Run: bash scripts/08-phase-4-upgrade-operator/step-3-verify-operator.sh
set -euo pipefail

NAMESPACE="${NAMESPACE:-panda}"
ARGOCD_NAMESPACE="${ARGOCD_NAMESPACE:-argocd}"
EXPECTED_VERSION="${EXPECTED_VERSION:-v26.1}"

echo "=== Phase 4 / Step 3: Verify Operator Version ==="
echo ""

echo "--- Operator image ---"
OPERATOR_IMAGE=$(kubectl get deployment/redpanda-controller-operator -n "${NAMESPACE}" \
  -o jsonpath='{.spec.template.spec.containers[0].image}')
echo "  ${OPERATOR_IMAGE}"

if echo "${OPERATOR_IMAGE}" | grep -q "${EXPECTED_VERSION}"; then
  echo "  PASS  Operator is running ${EXPECTED_VERSION}.x"
else
  echo "  FAIL  Expected ${EXPECTED_VERSION}.x — got ${OPERATOR_IMAGE}"
  exit 1
fi

echo ""
echo "--- Operator pods ---"
kubectl get pods -n "${NAMESPACE}" -l app.kubernetes.io/name=operator

echo ""
echo "--- CRD versions ---"
kubectl get crd redpandas.cluster.redpanda.com \
  -o jsonpath='controller-gen: {.metadata.annotations.controller-gen\.kubebuilder\.io/version}{"\n"}last-manager: {.metadata.managedFields[-1:].manager}{"\n"}last-updated: {.metadata.managedFields[-1:].time}{"\n"}'

echo ""
echo "--- ArgoCD Application status ---"
kubectl get application redpanda-operator -n "${ARGOCD_NAMESPACE}" \
  -o custom-columns='NAME:.metadata.name,SYNC:.status.sync.status,HEALTH:.status.health.status'

echo ""
echo "=== Step 3 complete. Proceed to step-4-verify-health.sh ==="
