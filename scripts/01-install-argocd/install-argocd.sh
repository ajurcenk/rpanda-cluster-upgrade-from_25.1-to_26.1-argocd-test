#!/usr/bin/env bash
set -euo pipefail

ARGOCD_VERSION="${ARGOCD_VERSION:-stable}"
ARGOCD_NAMESPACE="${ARGOCD_NAMESPACE:-argocd}"
ARGOCD_SERVICE_TYPE="${ARGOCD_SERVICE_TYPE:-NodePort}"  # NodePort | LoadBalancer | ClusterIP

echo "==> Installing ArgoCD (version: ${ARGOCD_VERSION}) into namespace '${ARGOCD_NAMESPACE}'"

# 1. Create namespace
kubectl create namespace "${ARGOCD_NAMESPACE}" --dry-run=client -o yaml | kubectl apply -f -

# 2. Apply ArgoCD manifests
if [[ "${ARGOCD_VERSION}" == "stable" ]]; then
  MANIFEST_URL="https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml"
else
  MANIFEST_URL="https://raw.githubusercontent.com/argoproj/argo-cd/v${ARGOCD_VERSION}/manifests/install.yaml"
fi

echo "==> Applying manifests from: ${MANIFEST_URL}"
# --server-side avoids the 262 KB annotation limit hit by the large applicationsets CRD
kubectl apply -n "${ARGOCD_NAMESPACE}" --server-side --force-conflicts -f "${MANIFEST_URL}"

# 3. Expose the ArgoCD server
if [[ "${ARGOCD_SERVICE_TYPE}" != "ClusterIP" ]]; then
  echo "==> Patching argocd-server service to type '${ARGOCD_SERVICE_TYPE}'"
  kubectl patch svc argocd-server \
    -n "${ARGOCD_NAMESPACE}" \
    -p "{\"spec\": {\"type\": \"${ARGOCD_SERVICE_TYPE}\"}}"
fi

# 4. Wait for rollout
echo "==> Waiting for ArgoCD server to be ready..."
kubectl rollout status deployment/argocd-server -n "${ARGOCD_NAMESPACE}" --timeout=180s

# 5. Print access info
echo ""
echo "==> ArgoCD is ready."

if [[ "${ARGOCD_SERVICE_TYPE}" == "NodePort" ]]; then
  NODE_PORT=$(kubectl get svc argocd-server -n "${ARGOCD_NAMESPACE}" \
    -o jsonpath='{.spec.ports[?(@.name=="https")].nodePort}')
  NODE_IP=$(kubectl get nodes -o jsonpath='{.items[0].status.addresses[?(@.type=="InternalIP")].address}')
  echo "    URL:  https://${NODE_IP}:${NODE_PORT}"
elif [[ "${ARGOCD_SERVICE_TYPE}" == "LoadBalancer" ]]; then
  echo "    Waiting for external IP (this may take a moment)..."
  kubectl wait --for=jsonpath='{.status.loadBalancer.ingress}' \
    svc/argocd-server -n "${ARGOCD_NAMESPACE}" --timeout=120s 2>/dev/null || true
  EXTERNAL_IP=$(kubectl get svc argocd-server -n "${ARGOCD_NAMESPACE}" \
    -o jsonpath='{.status.loadBalancer.ingress[0].ip}')
  echo "    URL:  https://${EXTERNAL_IP}"
else
  echo "    Service type is ClusterIP — use 'kubectl port-forward' to access:"
  echo "    kubectl port-forward svc/argocd-server -n ${ARGOCD_NAMESPACE} 8080:443"
  echo "    URL:  https://localhost:8080"
fi

# 6. Retrieve initial admin password
INITIAL_PASSWORD=$(kubectl get secret argocd-initial-admin-secret \
  -n "${ARGOCD_NAMESPACE}" \
  -o jsonpath='{.data.password}' | base64 -d)
echo ""
echo "    Username: admin"
echo "    Password: ${INITIAL_PASSWORD}"
echo ""
echo "==> Login with: argocd login --insecure --username admin --password '${INITIAL_PASSWORD}'"
echo "    (Change the password after first login)"
