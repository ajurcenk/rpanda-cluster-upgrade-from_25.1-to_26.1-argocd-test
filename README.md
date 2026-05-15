# Redpanda Cluster Upgrade 25.1 → 26.1 (ArgoCD)

End-to-end upgrade playbook for a Redpanda cluster from **v25.1.9** to **v26.1.1**,
driven by ArgoCD on a local `kind` cluster. Each phase is a git commit + ArgoCD
sync; the upgrade is fully reversible at every phase boundary.

> **Reference project:** The phase design and upgrade sequence are based on
> [redpanda-operator-upgrade-2.4x-26.1.x-aks](https://github.com/david-yu/redpanda-operator-upgrade-2.4x-26.1.x-aks)
> by David Yu, which covers the same upgrade path targeting AKS.

## Upgrade path

```
Operator  2.4.5 ──► 25.1.3 ──────────────► 25.3.4 ──────────────► 26.1.3
Broker    25.1.9 ──────────► 25.2.1 ──────────────► 25.3.5 ──────────────► 26.1.1
Console   v2 (chart) ──► v3 standalone ──► v3 operator-managed
          Phase 0   0a  0b   1        2   2b   3        4        5
```

| Step | Folder | Phase | What changes |
|------|--------|-------|--------------|
| 01 | `01-install-argocd` | — | ArgoCD installed on kind cluster |
| 02 | `02-deploy-redpanda-operator` | — | Operator v2.4.5 + Redpanda cluster v25.1.9 (baseline) |
| 03 | `03-phase-0a-upgrade-operator` | 0a | Operator 2.4.5 → 25.1.3 |
| 04 | `04-phase-0b-upgrade-chart` | 0b | Chart 5.10.x → embedded 25.1.x; Console v2 → v3 blue/green |
| 05 | `05-phase-1-upgrade-broker` | 1 | Broker v25.1.9 → v25.2.1 |
| 06 | `06-phase-2-upgrade-operator` | 2 | Operator 25.1.3 → 25.3.4 |
| 10 | `10-phase-2b-console-operator` | 2b | Console standalone v3 → operator-managed v3 |
| 07 | `07-phase-3-upgrade-broker` | 3 | Broker v25.2.1 → v25.3.5 |
| 08 | `08-phase-4-upgrade-operator` | 4 | Operator 25.3.4 → 26.1.3 |
| 09 | `09-phase-5-upgrade-broker` | 5 | Broker v25.3.5 → v26.1.1 |

---

## Setup

### Prerequisites

- [`kind`](https://kind.sigs.k8s.io/) — local Kubernetes cluster
- `kubectl`
- `helm`
- `git`
- `git-daemon` package (`dnf install git-daemon` on Fedora)

### 1. Clone the repository

```bash
git clone <this-repo>
cd cluster-upgrade-from_25.1-to_26.1-test-argocd
```

### 2. Configure environment

```bash
cp .env.example .env
```

Edit `.env` with your git daemon host IP:

```bash
GIT_DAEMON_HOST=172.18.0.1
GIT_REPO_NAME=cluster-upgrade-from_25.1-to_26.1-test-argocd
GIT_REPO_URL=git://172.18.0.1/cluster-upgrade-from_25.1-to_26.1-test-argocd
```

> **Note:** `repoURL` in `applications/*.yaml` and `scripts/02-deploy-redpanda-operator/argocd-app-redpanda-cluster.yaml`
> also hardcode this URL — update them when changing environments.

### 3. Start the git daemon

ArgoCD sources manifests from a local git daemon. Start it before running any ArgoCD syncs:

```bash
git daemon \
  --reuseaddr \
  --base-path=/path/to/projects \
  --export-all \
  --verbose \
  --listen=<host-ip> \
  --port=9418 \
  /path/to/projects/cluster-upgrade-from_25.1-to_26.1-test-argocd
```

Verify it is reachable:

```bash
git ls-remote git://<host-ip>/cluster-upgrade-from_25.1-to_26.1-test-argocd
```

### 4. Create the kind cluster

```bash
kind create cluster --name redpanda-upgrade
kubectl cluster-info --context kind-redpanda-upgrade
```

### 5. Install ArgoCD

```bash
bash scripts/01-install-argocd/install-argocd.sh
```

ArgoCD UI credentials are stored in `scripts/01-install-argocd/notes.md`.

Access the UI via port-forward:

```bash
kubectl port-forward svc/argocd-server -n argocd 8443:443
# open https://localhost:8443
```

### 6. Install Redpanda Operator CRDs

CRDs must be pre-installed before ArgoCD syncs the operator:

```bash
OPERATOR_VERSION=2.4.5 bash scripts/02-deploy-redpanda-operator/install-operator-crds.sh
```

---

## Running the upgrade

Execute steps in order. Each step directory contains numbered scripts — run them sequentially.

### Step 02 — Deploy baseline

```bash
bash scripts/02-deploy-redpanda-operator/deploy-redpanda-operator.sh
bash scripts/02-deploy-redpanda-operator/deploy-redpanda-cluster.sh
```

Deploys operator **v2.4.5** and Redpanda cluster **v25.1.9** via ArgoCD.

### Step 03 — Phase 0a: Upgrade operator 2.4.5 → 25.1.3

```bash
bash scripts/03-phase-0a-upgrade-operator/phase-0a-upgrade-operator.sh
```

### Step 04 — Phase 0b: Chart upgrade + Console v2 → v3

```bash
bash scripts/04-phase-0b-upgrade-chart/step-1-deploy-console-v3.sh
bash scripts/04-phase-0b-upgrade-chart/step-2-cutover-active-service.sh
bash scripts/04-phase-0b-upgrade-chart/step-3-upgrade-cluster.sh
bash scripts/04-phase-0b-upgrade-chart/step-4-verify.sh
```

> Re-run prerequisite: `manifests/console-v3-standalone.yaml` must exist.
> If Phase 2b has already run, restore it: `cp templates/console-v3-standalone.yaml manifests/`

### Step 05 — Phase 1: Broker v25.1.9 → v25.2.1

```bash
bash scripts/05-phase-1-upgrade-broker/step-1-verify-health.sh
bash scripts/05-phase-1-upgrade-broker/step-2-backup-cr.sh
bash scripts/05-phase-1-upgrade-broker/step-3-upgrade-broker.sh
bash scripts/05-phase-1-upgrade-broker/step-4-monitor.sh
bash scripts/05-phase-1-upgrade-broker/step-5-verify.sh
```

### Step 06 — Phase 2: Operator 25.1.3 → 25.3.4

```bash
bash scripts/06-phase-2-upgrade-operator/step-1-backup.sh
bash scripts/06-phase-2-upgrade-operator/step-2-upgrade-operator.sh
bash scripts/06-phase-2-upgrade-operator/step-3-verify-operator.sh
bash scripts/06-phase-2-upgrade-operator/step-4-verify-health.sh
```

### Step 10 — Phase 2b: Console standalone → operator-managed

Slots between Phase 2 and Phase 3. The Console CRD is available after Phase 2.

```bash
bash scripts/10-phase-2b-console-operator/step-1-verify.sh
bash scripts/10-phase-2b-console-operator/step-2-cutover.sh
bash scripts/10-phase-2b-console-operator/step-3-verify-cutover.sh
bash scripts/10-phase-2b-console-operator/step-4-cleanup-standalone.sh
```

### Step 07 — Phase 3: Broker v25.2.1 → v25.3.5

```bash
bash scripts/07-phase-3-upgrade-broker/step-1-audit-topics.sh
bash scripts/07-phase-3-upgrade-broker/step-2-verify-health.sh
bash scripts/07-phase-3-upgrade-broker/step-3-backup-cr.sh
bash scripts/07-phase-3-upgrade-broker/step-4-upgrade-broker.sh
bash scripts/07-phase-3-upgrade-broker/step-5-monitor.sh
bash scripts/07-phase-3-upgrade-broker/step-6-verify.sh
```

### Step 08 — Phase 4: Operator 25.3.4 → 26.1.3

```bash
bash scripts/08-phase-4-upgrade-operator/step-1-backup.sh
bash scripts/08-phase-4-upgrade-operator/step-2-upgrade-operator.sh
bash scripts/08-phase-4-upgrade-operator/step-3-verify-operator.sh
bash scripts/08-phase-4-upgrade-operator/step-4-verify-health.sh
```

> If a `ServiceMonitor` reconciliation error occurs (scheme: HTTPS):
> ```bash
> bash scripts/08-phase-4-upgrade-operator/fix-servicemonitor.sh
> ```

### Step 09 — Phase 5: Broker v25.3.5 → v26.1.1

Requires Kubernetes >= 1.32.

```bash
bash scripts/09-phase-5-upgrade-broker/step-1-verify-k8s-version.sh
bash scripts/09-phase-5-upgrade-broker/step-2-verify-health.sh
bash scripts/09-phase-5-upgrade-broker/step-3-backup-cr.sh
bash scripts/09-phase-5-upgrade-broker/step-5-upgrade-broker.sh
bash scripts/09-phase-5-upgrade-broker/step-6-monitor.sh
bash scripts/09-phase-5-upgrade-broker/step-7-verify.sh
```

---

## Directory structure

```
.
├── applications/          # ArgoCD Application manifests (one per phase)
├── manifests/             # Redpanda CR and Console manifests (ArgoCD source)
├── scripts/               # Numbered step directories (01–10)
├── templates/             # Preserved manifests for re-runs (not deployed by ArgoCD)
├── values/                # Helm values overlays for operator upgrades
├── .env                   # Local environment config (gitignored)
└── .env.example           # Template for .env
```

## Accessing Console

```bash
kubectl port-forward svc/redpanda-console-active -n panda 8080:8080
# open http://localhost:8080
```

## Tearing down

```bash
bash scripts/02-deploy-redpanda-operator/uninstall-redpanda-cluster.sh
bash scripts/02-deploy-redpanda-operator/uninstall-operator.sh
kind delete cluster --name redpanda-upgrade
```
