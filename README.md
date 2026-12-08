<div align="center">

<img src="./docs/assets/brand_icon.svg" align="center"/>

### My Homelab Gitops repository

_... managed with Flux, Renovate, and GitHub Actions_ 🤖

</div>

<div align="center">

[![Talos](https://kromgo.hoohoot.org/badges/talos_version)](https://talos.dev)
&nbsp;&nbsp;
[![Kubernetes](https://kromgo.hoohoot.org/badges/kubernetes_version)](https://kubernetes.io)
&nbsp;&nbsp;

</div>
<div align="center">

![Alert Manager Heartbeat](https://healthchecks.io/b/2/54405929-0cab-4e44-9404-07ac4f54da8a.svg)

[![Node-Count](https://kromgo.hoohoot.org/badges/cluster_node_count)](https://github.com/home-operations/kromgo)
&nbsp;&nbsp;
[![Nodes-Memory](https://kromgo.hoohoot.org/badges/cluster_total_ram)](https://github.com/home-operations/kromgo)
&nbsp;&nbsp;
[![Pod-Count](https://kromgo.hoohoot.org/badges/cluster_pod_count)](https://github.com/home-operations/kromgo)
&nbsp;&nbsp;
[![CPU-Usage](https://kromgo.hoohoot.org/badges/cluster_cpu_usage)](https://github.com/home-operations/kromgo)
&nbsp;&nbsp;
[![Memory-Usage](https://kromgo.hoohoot.org/badges/cluster_memory_usage)](https://github.com/home-operations/kromgo)
&nbsp;&nbsp;
[![Power-Usage](https://kromgo.hoohoot.org/badges/cluster_power_usage)](https://github.com/home-operations/kromgo)
&nbsp;&nbsp;
[![Age-Days](https://kromgo.hoohoot.org/badges/cluster_age_days)](https://github.com/home-operations/kromgo)
&nbsp;&nbsp;
[![Uptime-Days](https://kromgo.hoohoot.org/badges/cluster_uptime_days)](https://github.com/home-operations/kromgo)
&nbsp;&nbsp;
</div>

## 🚀 Bootstrap

1. Setup talos nodes: `just talos apply-node <node> --insecure` for each node, then `talosctl bootstrap`
2. Push the GitHub mirror deploy key: `just flux deploy-key`
3. Setup Flux: `just flux bootstrap` (syncs from the GitHub mirror, since Forgejo runs inside the cluster)
4. Once Forgejo is restored and serves `hoohoot/homelabitty`: `just flux source-forgejo`

The source of truth is [Forgejo](https://git.hoohoot.org/hoohoot/homelabitty); GitHub is a read-only push mirror.
If Forgejo is down and Flux needs a fix to bring it back, push the fix to GitHub directly, run
`just flux source-github` (break-glass), then push the same commit to Forgejo and run `just flux source-forgejo`.

All operational recipes live in [just](https://just.systems) modules (`.just/`, `talos/mod.just`, `ansible/mod.just`);
tools are pinned by [mise](https://mise.jdx.dev). Run `just` to list the modules and `just --list <module>` for their recipes.

## 🛠️ Talos and Kubernetes Maintenance

### ⚙️ Updating Talos node configuration

> [!IMPORTANT]
> Node configs are minijinja templates in `talos/` (see `talos/README.md`). In some cases you **not
> only need to apply the configuration but also upgrade talos** to apply new configuration.

```sh
# Render a node's machine config to stdout
just talos render-config <node>
# Apply the config to the node (extra args are passed to talosctl apply-config)
just talos apply-node <node>
# e.g. just talos apply-node fitz --dry-run
```

### ⬆️ Updating Talos and Kubernetes versions

Talos and Kubernetes upgrades are performed in-cluster by
[tuppr](https://github.com/home-operations/tuppr) (`kubernetes/apps/system-upgrade/tuppr/`);
renovate bumps its versions together with the image pins in `talos/*.yaml.j2`. Manual fallbacks:

```sh
# Upgrade a node to the Talos version pinned in talos/cluster.yaml.j2
just talos upgrade-node <node>
# Upgrade the cluster to a newer Kubernetes version
just talos upgrade-k8s <version>
```

## 🔧 Hardware

| Name      | Device                   | CPU               | OS Disk    | Data Disk(s)                      | RAM  | OS            | Purpose           |
| --------- | ------------------------ | ----------------- | ---------- | --------------------------------- | ---- | ------------- | ----------------- |
| Fitz      | Dell Optiplex 3080 Micro | i5-10500T         | 500GB NVMe | 1TB SSD                           | 32GB | Talos         | K8S Control Plane |
| Nighteyes | Dell Optiplex 3080 Micro | i5-10500T         | 500GB NVMe | 1TB SSD                           | 32GB | Talos         | K8S Control Plane |
| Chade     | Dell Optiplex 3080 Micro | i5-10500T         | 500GB NVMe | 1TB SSD                           | 32GB | Talos         | K8S Control Plane |
| Fool      | Dell Optiplex 3090 Micro | i5-10500T         | 500GB NVMe | 1TB SSD                           | 64GB | Talos         | K8S Worker        |
| Burrich   | Dell Optiplex 3090 Micro | i5-10500T         | 500GB NVMe | 1TB SSD                           | 64GB | Talos         | K8S Worker        |
| Bee       | Dell Optiplex 3090 Micro | i5-10500T         | 500GB NVMe | 1TB SSD                           | 64GB | Talos         | K8S Worker        |
| Verity    | DIY NAS                  | Ryzen 5 Pro 5650G | 1TB NVMe   | 4*18TB + 2\*22TB (mirrored vdevs) | 32GB | TrueNAS SCALE | NAS (NFS/Backup)  |
| Shrewd    | Synology DS1520+         | -                 | -          | 5*4TB (RAID 5)                    | -    | -             | NAS (NFS/Backup)  |
| Chivalry  | UniFi Dream Pro Max      | -                 | -          | -                                 | -    | -             | Router            |
| Molly     | UniFi Switch Pro Max 24  | -                 | -          | -                                 | -    | -             | 2.5Gb Switch      |

## ☁️ Cloud Services

| Service                                   | Use                                                            | Cost                 |
| ----------------------------------------- | -------------------------------------------------------------- | -------------------- |
| [Pushover](https://pushover.net)          | Alerts & Notifications                                         | 5$ one-time purchase |
| [Cloudflare](https://www.cloudflare.com/) | Domain                                                         | Free                 |
| [GitHub](https://github.com/)             | Hosting this repository and continuous integration/deployments | Free                 |

## 🖥️ Tech Stack

|                                                                                                                                                                   | Name                                                                          | Description                                                                                            |
| :---------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------ |
| <img width="32" src="https://github.com/cncf/artwork/raw/main/projects/kubernetes/icon/color/kubernetes-icon-color.svg">                                          | [Kubernetes](https://kubernetes.io/)                                          | An open-source system for automating deployment, scaling, and management of containerized applications |
| <img width="32" src="https://github.com/cncf/artwork/raw/main/projects/flux/icon/color/flux-icon-color.svg">                                                      | [FluxCD](https://fluxcd.io/)                                                  | GitOps tool for deploying applications to Kubernetes                                                   |
| <img width="32" src="https://www.talos.dev/images/logo.svg">                                                                                                      | [Talos Linux](https://www.talos.dev/)                                         | Talos Linux is Linux designed for Kubernetes                                                           |
| <img width="32" src="https://github.com/cncf/artwork/raw/main/projects/cilium/icon/color/cilium_icon-color.svg">                                                  | [Cilium](https://cilium.io/)                                                  | eBPF-based networking, network policies and BGP load balancing                                         |
| <img width="32" src="https://github.com/cncf/artwork/raw/main/projects/containerd/icon/color/containerd-icon-color.svg">                                          | [containerd](https://containerd.io/)                                          | Container runtime integrated with Talos Linux                                                          |
| <img width="32" src="https://github.com/cncf/artwork/raw/main/projects/coredns/icon/color/coredns-icon-color.svg">                                                | [CoreDNS](https://coredns.io/)                                                | A DNS server that operates via chained plugins                                                         |
| <img width="32" src="https://github.com/cncf/artwork/raw/main/projects/envoy/icon/color/envoy-icon-color.svg">                                                    | [Envoy Gateway](https://gateway.envoyproxy.io/)                               | Gateway API implementation for internal and external traffic                                           |
| <img width="32" src="https://github.com/kubernetes-sigs.png">                                                                                                     | [ExternalDNS](https://github.com/kubernetes-sigs/external-dns)                | Synchronizes exposed services and routes with DNS providers                                            |
| <img width="32" src="https://github.com/cncf/artwork/raw/main/projects/cert-manager/icon/color/cert-manager-icon-color.svg">                                      | [Cert Manager](https://cert-manager.io/)                                      | X.509 certificate management for Kubernetes                                                            |
| <img width="32" src="https://github.com/cncf/artwork/raw/main/projects/helm/icon/color/helm-icon-color.svg">                                                      | [Helm](https://helm.sh)                                                       | The Kubernetes package manager                                                                         |
| <img width="32" src="https://github.com/spegel-org.png">                                                                                                          | [Spegel](https://spegel.dev/)                                                 | Stateless cluster-local OCI registry mirror                                                            |
| <img width="32" src="./docs/assets/rook.png">                                                                                                                     | [Rook Ceph](https://rook.io/)                                                 | Highly scalable distributed storage solution for block storage, object storage, and shared filesystems |
| <img width="32" src="https://raw.githubusercontent.com/cncf/artwork/3f0fb8808bff60f0899233e5e49aa1af055bb6ab/archived/openebs/icon/color/openebs-icon-color.svg"> | [OpenEBS](https://openebs.io)                                                 | Container-attached storage                                                                             |
| <img width="32" src="https://github.com/home-operations.png">                                                                                                     | [Kopiur](https://github.com/home-operations/kopiur)                           | Kopia-based PVC snapshot and backup operator                                                           |
| <img width="32" src="https://github.com/CrunchyData.png">                                                                                                         | [Crunchy Postgres Operator](https://github.com/CrunchyData/postgres-operator) | PostgreSQL clusters with pgBackRest backups                                                            |
| <img width="32" src="https://github.com/dragonflydb.png">                                                                                                         | [Dragonfly](https://www.dragonflydb.io/)                                      | Redis-compatible in-memory data store                                                                  |
| <img width="32" src="https://github.com/hashicorp.png">                                                                                                           | [Vault](https://www.vaultproject.io/)                                         | Secrets management backend for application credentials                                                 |
| <img width="32" src="https://github.com/external-secrets.png">                                                                                                    | [External Secrets](https://external-secrets.io/)                              | Syncs secrets from Vault into Kubernetes                                                               |
| <img width="32" src="https://github.com/getsops.png">                                                                                                             | [SOPS](https://getsops.io/)                                                   | Encrypted cluster-level secrets in Git                                                                 |
| <img width="32" src="https://github.com/goauthentik.png">                                                                                                         | [Authentik](https://goauthentik.io/)                                          | Identity provider for SSO (OIDC) and forward authentication                                            |
| <img width="32" src="https://github.com/VictoriaMetrics.png">                                                                                                     | [VictoriaMetrics](https://victoriametrics.com/)                               | Monitoring stack and time series database (metrics, alerting)                                          |
| <img width="32" src="https://github.com/VictoriaMetrics.png">                                                                                                     | [VictoriaLogs](https://docs.victoriametrics.com/victorialogs/)                | Log collection and storage                                                                             |
| <img width="32" src="https://grafana.com/static/img/menu/grafana2.svg">                                                                                           | [Grafana](https://grafana.com)                                                | Analytics & monitoring solution for every database.                                                    |
| <img width="32" src="https://github.com/renovatebot.png">                                                                                                         | [Renovate](https://www.mend.io/renovate/)                                     | Automated dependency updates                                                                           |
