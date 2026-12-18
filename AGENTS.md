# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

GitOps homelab repository managing a Talos Linux Kubernetes cluster ("hoohoot") via Flux CD. All changes are deployed by pushing to `main` — Flux reconciles the Git state to the cluster.

The source of truth is `hoohoot/homelabitty` on the in-cluster Forgejo (`git.hoohoot.org`); Flux pulls it over SSH with a read-only deploy key, as `ssh://git@git.hoohoot.org/...` with source-controller pinning `git.hoohoot.org` to the `forgejo-ssh` LoadBalancer IP (`192.168.42.50`) so traffic skips the gateway; the URL must stay on `git.hoohoot.org` for konflate to recognise the cluster source as the repository under review. `github.com/lucas-dclrcq/homelabitty` is a push mirror fed by Forgejo, used by Flux only at bootstrap or break-glass (`kubernetes/bootstrap/flux-source`, `just flux source-github` / `just flux source-forgejo`). PRs and Renovate live on Forgejo.

Pocket ID users and groups live in the private `hoohoot/homelabitty-identities` Forgejo repository (`GitRepository` `flux-system/homelabitty-identities`, applied by the `security/pocket-id-identities` Kustomization), because this repository is mirrored publicly. Never commit people's names, usernames or addresses here.

## Common Commands

### Direct CLI

```bash
flux get ks -A                       # List all Flux Kustomizations and their status
flux get hr -A                       # List all HelmReleases and their status
flux logs --kind=HelmRelease --name=<app>  # Flux logs for a specific app
kubectl get hr -A                    # Quick HelmRelease status check
```

## Architecture

### Deployment Flow

```
Git push → Flux GitRepository → cluster-apps Kustomization → per-namespace Kustomization → per-app Kustomization → HelmRelease/resources
```

The top-level `kubernetes/flux/apps.yaml` defines `cluster-apps` which patches all child Kustomizations with: SOPS decryption, variable substitution (from optional `cluster-user-settings`/`cluster-user-secrets`), and HelmRelease defaults (retry strategies, CRD handling, cleanup).

### Directory Layout

```
kubernetes/
├── apps/<namespace>/<app>/          # Application deployments
│   ├── ks.yaml                      # Flux Kustomization (metadata, deps, components)
│   └── app/
│       ├── kustomization.yaml       # Kustomize resource list
│       ├── helmrelease.yaml         # Helm chart values
│       ├── ocirepository.yaml       # OCI chart source
│       └── externalsecret.yaml      # Secret injection (if needed)
├── bootstrap/flux/                  # Flux bootstrap resources
├── bootstrap/flux-source/           # Flux config pinned to the GitHub mirror (bootstrap/break-glass)
├── components/                      # Reusable Kustomize components
│   ├── common/                      # Base (namespace, alerts, repos, sops)
│   ├── dragonfly/                   # Redis cache sidecar
│   ├── security-policy/             # Forward auth policy
│   └── volsync/                     # Backup component
└── flux/                            # Flux config (repos, settings)
```

Each namespace directory has a `kustomization.yaml` that includes the `common` component and lists all `ks.yaml` files for that namespace.

### App Structure Pattern

**ks.yaml** (Flux Kustomization): defines app name, namespace, path, dependencies, components, and `postBuild.substitute` vars. Uses YAML anchors (`&app`, `&namespace`) for DRY naming.

**helmrelease.yaml**: most apps use the [bjw-s app-template](https://github.com/bjw-s-labs/helm-charts) chart via OCI. Chart sources are always `OCIRepository` resources — never `HelmRepository`. Charts only published as classic Helm repos are proxied through [ocharted](https://github.com/home-operations/charts/tree/main/charts/ocharted) as `oci://ocharted.hoohoot.org/<repo-host>/<repo-path>/<chart>`.

**Variable substitution**: domains and other non-secret values (timezone, UID/GID, load balancer IPs, hostnames) are hardcoded directly in manifests. The `APP` variable is set per-app in `ks.yaml`. Flux substitution is only used for genuinely secret values sourced from Vault-backed secrets. App credentials must go through Vault via ExternalSecret.

**Multi-component apps**: When an app requires a separate backing service (e.g., app + MongoDB), split into multiple Flux Kustomizations in the same `ks.yaml` (separated by `---`), each pointing to its own subdirectory. Use `dependsOn` for ordering. Each component gets its own VolSync volume. Do NOT combine unrelated services in the same controller/pod — VolSync PVCs are RWO and each Kustomization with the VolSync component creates exactly one PVC named `${APP}`.

```
<app>/
├── ks.yaml              # Multiple Flux Kustomizations
├── app/                 # Main application
│   ├── kustomization.yaml
│   ├── helmrelease.yaml
│   └── ...
└── <backing-service>/   # e.g., mongodb/
    ├── kustomization.yaml
    ├── helmrelease.yaml
    └── ...
```

### Secrets

- **HashiCorp Vault** (preferred for app secrets): `ExternalSecret` resources pull from the `hashicorp-vault` ClusterSecretStore. Vault path convention: `apps/<namespace>/<app-name>` (e.g., `sqq/rocket-chat`). Use `envFrom` with a `secretRef` in the HelmRelease to inject credentials.
- **SOPS + Age**: files matching `*.sops.yaml` are encrypted. Flux decrypts automatically via the `sops-age` secret. Used for cluster-level secrets, not app credentials.
- **CrunchyData PGO secrets**: Apps using PostgreSQL pull DB credentials via namespace-specific `ClusterSecretStore` (e.g., `crunchy-pgo-sqq-secrets`).
- **Config**: `.sops.yaml` defines encryption rules; `age.key` holds the Age key.

### Networking

- **Envoy Gateway**: internal (`192.168.42.47`) and external (`192.168.42.48`) gateways in `network` namespace. LoadBalancer IPs live in the "Kubernetes Services" VLAN (`192.168.42.0/24`) and are announced to the router over BGP only.
- **Routes**: apps define `route` in HelmRelease values with `parentRefs` pointing to `internal` or `external` gateway.
- **Pod labels** like `ingress.home.arpa/envoy-external: allow` control network policy access.

### Key Infrastructure

- **Cluster**: Talos Linux, 3 control plane + 3 worker nodes, API at `k8s.lulice.lan` (`192.168.42.42`, Cilium BGP LoadBalancer `kube-system/kube-api`)
- **Storage**: Rook Ceph, NFS (TrueNAS), MinIO, Garage, VolSync backups
- **Databases**: CrunchyData PGO (PostgreSQL Operator) with pgBackRest
- **Monitoring**: Prometheus + Grafana + Loki + Alloy (observability namespace)
- **CI**: Tekton + Pipelines-as-Code, installed by the Tekton Operator (`tekton-operator` namespace, `TektonConfig` in `tekton-operator/tekton-operator/config`, components in `tekton-pipelines`, dashboard at `tekton.hoohoot.xyz`). Forgejo webhooks reach the PaC controller in-cluster; PipelineRuns live in each project's `.tekton/` and run in `development`. Reusable StepActions/Tasks/Pipelines (git clone, Vault secrets, image build/push, release-please-style releases with cocogitto) are in `kubernetes/apps/development/tekton-catalog` (see its README); per-project `Repository` CRs and ServiceAccounts in `kubernetes/apps/development/pipelines-as-code`, Vault access via `just vault ci-role <project>`. `development/forgejo-runner` (Forgejo Actions) is still running for the repos not migrated yet.

### Talos Management

Node configs are minijinja templates in `talos/` (`cluster.yaml.j2` + role + `nodes/<role>/<node>.yaml.j2`), layered with `talosctl machineconfig patch` and fed secrets from `talos/talsecret.sops.yaml` at render time. Use `just talos render-config <node>` to inspect, `just talos apply-node <node>` to apply; see `talos/README.md`.

### Task Runner

`just` is the only task runner (pinned with the other tools in `.mise.toml`). Root `.justfile` wires the modules: `flux` (deploy key, bootstrap, source-github/source-forgejo, reconcile), `sops` (age-keygen, encrypt), `kube` (`just kube test` renders every Kustomization/HelmRelease with flate), `sync`, `rook`, `talos`, `ansible`. `.minijinja.toml` configures `minijinja-cli` for the Talos templates.

### Renovate

Automated dependency updates via Renovate. Config in `.renovaterc.json5` with presets in `.renovate/`. Handles Flux manifests, Docker image digests, and Helm chart versions. Files matching `*.sops.*` are excluded.

### Label Convention

`app.kubernetes.io/name` is set via `commonMetadata.labels` in `ks.yaml` and propagates to all resources. Use `app.kubernetes.io/component` for labels that must survive Flux's `commonMetadata` override. The label `substitution.flux.home.arpa/disabled` opts out of variable substitution.

### Documentation

All documentation, README files, comments, and commit messages must be written in English.
