#!/usr/bin/env bash
# Check which resources in the redpanda-operator ArgoCD Application are OutOfSync
# or Missing (desired in manifest but not present in the cluster).
#
# Run: bash scripts/06-phase-2-upgrade-operator/check-out-of-sync.sh
set -euo pipefail

ARGOCD_NAMESPACE="${ARGOCD_NAMESPACE:-argocd}"

echo "=== redpanda-operator: Sync & Missing Resource Report ==="
echo ""

echo "--- Overall sync status ---"
kubectl get application redpanda-operator -n "${ARGOCD_NAMESPACE}" \
  -o custom-columns='NAME:.metadata.name,SYNC:.status.sync.status,HEALTH:.status.health.status'

# ── Full resource table ───────────────────────────────────────────────────────
echo ""
echo "--- Full resource list ---"
printf "%-40s %-50s %-12s %-12s\n" "KIND" "NAME" "SYNC" "HEALTH"
printf "%-40s %-50s %-12s %-12s\n" "----" "----" "----" "------"
kubectl get application redpanda-operator -n "${ARGOCD_NAMESPACE}" \
  -o jsonpath='{range .status.resources[*]}{.kind}{"\t"}{.name}{"\t"}{.status}{"\t"}{.health.status}{"\n"}{end}' \
  | while IFS=$'\t' read -r kind name sync health; do
      printf "%-40s %-50s %-12s %-12s\n" "${kind}" "${name}" "${sync:-unknown}" "${health:-unknown}"
    done

# ── Missing: desired by ArgoCD but not found in cluster ──────────────────────
echo ""
echo "--- Missing resources (in desired manifest but NOT in cluster) ---"
MISSING=$(kubectl get application redpanda-operator -n "${ARGOCD_NAMESPACE}" \
  -o jsonpath='{range .status.resources[*]}{.kind}{"\t"}{.name}{"\t"}{.namespace}{"\t"}{.health.status}{"\n"}{end}' \
  | grep -i "Missing" || true)

if [[ -z "${MISSING}" ]]; then
  echo "    None — all desired resources exist in the cluster."
else
  printf "%-40s %-50s %-20s\n" "KIND" "NAME" "NAMESPACE"
  echo "${MISSING}" | while IFS=$'\t' read -r kind name ns _health; do
    printf "%-40s %-50s %-20s\n" "${kind}" "${name}" "${ns}"
    # Try to verify it's truly absent from the cluster
    NS="${ns:-${ARGOCD_NAMESPACE}}"
    if kubectl get "${kind,,}" "${name}" -n "${NS}" &>/dev/null; then
      echo "    ^ NOTE: resource exists in cluster (health probe may be lagging)"
    else
      echo "    ^ CONFIRMED absent from cluster"
    fi
  done
fi

# ── OutOfSync: exist in cluster but differ from desired state ─────────────────
echo ""
echo "--- OutOfSync resources (exist in cluster but differ from desired state) ---"
OUTOFSYNC=$(kubectl get application redpanda-operator -n "${ARGOCD_NAMESPACE}" \
  -o jsonpath='{range .status.resources[*]}{.kind}{"\t"}{.name}{"\t"}{.namespace}{"\t"}{.status}{"\n"}{end}' \
  | grep -i "OutOfSync" || true)

if [[ -z "${OUTOFSYNC}" ]]; then
  echo "    None — all existing resources match the desired state."
else
  printf "%-40s %-50s %-20s\n" "KIND" "NAME" "NAMESPACE"
  echo "${OUTOFSYNC}" | while IFS=$'\t' read -r kind name ns _status; do
    printf "%-40s %-50s %-20s\n" "${kind}" "${name}" "${ns:-panda}"
  done
fi

# ── Sync conditions / errors ──────────────────────────────────────────────────
echo ""
echo "--- Sync conditions / errors ---"
CONDITIONS=$(kubectl get application redpanda-operator -n "${ARGOCD_NAMESPACE}" \
  -o jsonpath='{range .status.conditions[*]}{.type}{": "}{.message}{"\n"}{end}' 2>/dev/null)
if [[ -z "${CONDITIONS}" ]]; then
  echo "    No conditions reported."
else
  echo "${CONDITIONS}"
fi

# ── Last sync result ──────────────────────────────────────────────────────────
echo ""
echo "--- Last sync result ---"
kubectl get application redpanda-operator -n "${ARGOCD_NAMESPACE}" \
  -o jsonpath='revision: {.status.sync.revision}{"\n"}message:  {.status.operationState.message}{"\n"}'
