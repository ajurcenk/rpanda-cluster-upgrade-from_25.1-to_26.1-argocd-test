#!/usr/bin/env bash
# Fix ServiceMonitor reconciliation error in Phase 4 (operator 26.1.x).
#
# Root cause: operator chart v26.1.x renders ServiceMonitor with
#   spec.endpoints[0].scheme: HTTPS  (uppercase)
# but the Prometheus Operator CRD on this cluster only accepts lowercase:
#   spec.endpoints[0].scheme: https
#
# Fix: patch the live ServiceMonitor to lowercase the scheme, then disable
# monitoring in the ArgoCD Application to prevent ArgoCD from re-applying
# the uppercase value on the next sync.
#
# Run: bash scripts/08-phase-4-upgrade-operator/fix-servicemonitor.sh
set -euo pipefail

NAMESPACE="${NAMESPACE:-panda}"
ARGOCD_NAMESPACE="${ARGOCD_NAMESPACE:-argocd}"
SM_NAME="redpanda-controller-operator-metrics-monitor"
REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
APP_MANIFEST="${REPO_ROOT}/applications/phase-4-operator-26.1.yaml"

echo "=== Fix: ServiceMonitor scheme HTTPS → https ==="
echo ""

# ── Step 1: Patch the live ServiceMonitor ────────────────────────────────────
echo "==> Checking current ServiceMonitor scheme..."
CURRENT_SCHEME=$(kubectl get servicemonitor "${SM_NAME}" -n "${NAMESPACE}" \
  -o jsonpath='{.spec.endpoints[0].scheme}' 2>/dev/null || echo "not-found")
echo "    Current scheme: '${CURRENT_SCHEME}'"

if [[ "${CURRENT_SCHEME}" == "not-found" ]]; then
  echo "    ServiceMonitor not found — nothing to patch."
elif [[ "${CURRENT_SCHEME}" == "https" ]]; then
  echo "    Scheme already lowercase — no patch needed."
else
  echo "==> Patching ServiceMonitor scheme to lowercase 'https'..."
  kubectl patch servicemonitor "${SM_NAME}" -n "${NAMESPACE}" \
    --type='json' \
    -p='[{"op":"replace","path":"/spec/endpoints/0/scheme","value":"https"}]'
  echo "    Patched successfully."
fi

# ── Step 2: Disable monitoring in Application to prevent ArgoCD re-applying ──
echo ""
echo "==> Updating phase-4 Application: monitoring.enabled: true → false..."
sed -i 's/monitoring:\n          enabled: true/monitoring:\n          enabled: false/' "${APP_MANIFEST}" 2>/dev/null || true

# Use python for reliable multi-line replacement
python3 - "${APP_MANIFEST}" <<'PYEOF'
import sys, re
path = sys.argv[1]
with open(path) as f:
    content = f.read()
# Replace monitoring.enabled: true with monitoring.enabled: false in values block
updated = re.sub(
    r'(monitoring:\s*\n\s+enabled:)\s*true',
    r'\1 false',
    content
)
with open(path, 'w') as f:
    f.write(updated)
print(f"    Updated {path}")
PYEOF

echo ""
echo "==> Re-syncing redpanda-operator to apply updated Application..."
kubectl apply -f "${APP_MANIFEST}" -n "${ARGOCD_NAMESPACE}"

kubectl -n "${ARGOCD_NAMESPACE}" patch application redpanda-operator \
  --type merge -p '{"operation":{"sync":{"syncStrategy":{"hook":{}}}}}'

echo "==> Waiting for redpanda-operator to become Synced..."
kubectl wait application redpanda-operator \
  -n "${ARGOCD_NAMESPACE}" \
  --for=jsonpath='{.status.sync.status}'=Synced \
  --timeout=180s

echo "==> Waiting for redpanda-operator to become Healthy..."
kubectl wait application redpanda-operator \
  -n "${ARGOCD_NAMESPACE}" \
  --for=jsonpath='{.status.health.status}'=Healthy \
  --timeout=180s

echo ""
echo "--- Final ArgoCD Application status ---"
kubectl get application redpanda-operator -n "${ARGOCD_NAMESPACE}" \
  -o custom-columns='NAME:.metadata.name,SYNC:.status.sync.status,HEALTH:.status.health.status'

echo ""
echo "=== Fix applied. ServiceMonitor patched and monitoring disabled in Application. ==="
