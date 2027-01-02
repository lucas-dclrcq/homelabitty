# Observability

The `observability` namespace hosts the cluster's observability stack, based on the
[VictoriaMetrics stack](https://docs.victoriametrics.com/) (metrics + logs + traces) with
**Grafana** as the visualization interface.

## Architecture

```mermaid
flowchart TB
    subgraph src["Metric sources"]
        direction LR
        k8s["kubelet · node-exporter<br/>kube-state-metrics · etcd"]
        apps["apps via ServiceMonitor<br/>PodMonitor · Probe"]
        gatus["Gatus<br/>app endpoint checks"]
        ext["snmp-exporter · smartctl-exporter<br/>prometheus-pushgateway"]
    end

    subgraph vm["VictoriaMetrics stack"]
        vmagent[vmagent<br/>scrape]
        vms[("vmsingle<br/>VictoriaMetrics<br/>30d · 75Gi")]
        vmalert[vmalert<br/>rules]
        am[alertmanager]
    end

    subgraph logs["Logs"]
        va["vector-agent<br/>DaemonSet"]
        pi["NTP Pi journal<br/>vector · ansible"]
        vagg["vector-aggregator<br/>Deployment ×2"]
        vlogs[("victoria-logs<br/>7d · 50Gi")]
    end

    vts[("vtsingle<br/>VictoriaTraces<br/>OTLP gRPC :4317")]

    subgraph ui["Visualization"]
        grafana[Grafana]
        karma[Karma]
        kromgo[Kromgo]
    end

    src --> vmagent
    vmagent --> vms
    vms --> vmalert
    vmalert -->|"alerts"| am
    am --> karma
    va -->|"vector protocol :6000"| vagg
    pi -->|"vector-ingest LB :6000"| vagg
    vagg -->|"elasticsearch bulk"| vlogs
    vms --> grafana
    vlogs --> grafana
    vts --> grafana
    am --> grafana
    vms --> kromgo
    apps -->|"OTLP"| vts
```

## Components

| Component                | Role                                                                             | Endpoint                      |
| ------------------------ | -------------------------------------------------------------------------------- | ----------------------------- |
| `vmagent`                | Scrapes metrics (kubelet, node-exporter, kube-state-metrics, etcd, apps)         | —                             |
| `vmsingle`               | VictoriaMetrics metric storage (30d retention)                                   | `victoriametrics.hoohoot.xyz` |
| `vmalert`                | Evaluates alerting and recording rules                                           | —                             |
| `alertmanager`           | Alert routing                                                                    | `alertmanager.hoohoot.xyz`    |
| `vtsingle`               | Trace ingestion (OTLP gRPC 4317, VictoriaTraces)                                 | —                             |
| `victoria-logs`          | Log storage (7d retention)                                                       | `vlogs.hoohoot.xyz`           |
| `vector-agent`           | Node DaemonSet: tails pod logs, forwards them to the aggregator                  | —                             |
| `vector-aggregator`      | Reshapes pod + host logs and writes them to VictoriaLogs                         | `vector-ingest.hoohoot.xyz`   |
| `grafana`                | Dashboards + datasources (Prometheus, Alertmanager, VictoriaLogs, Tempo, Jaeger) | `grafana.hoohoot.org`         |
| `karma`                  | Alert dashboard (reads Alertmanager)                                             | `karma.hoohoot.xyz`           |
| `kromgo`                 | Cluster status badges (reads VictoriaMetrics)                                    | `kromgo.hoohoot.org`          |
| `gatus`                  | App endpoint checks, generated from annotated HTTPRoutes by `gatus-sidecar`      | `gatus.hoohoot.xyz`           |
| `blackbox-exporter`      | LAN device, internet and VPN probes (`lan` and `vpn`)                            | —                             |
| `snmp-exporter`          | Network device metrics via SNMP                                                  | —                             |
| `smartctl-exporter`      | Disk S.M.A.R.T. metrics                                                          | —                             |
| `prometheus-pushgateway` | Receives pushed metrics                                                          | —                             |
| `prometheus-crds`        | Prometheus CRDs (ServiceMonitor, PodMonitor, Probe…)                             | —                             |
| `silence-operator`       | Declarative Alertmanager silences (Ceph, NFS, TrueNAS…)                          | —                             |
| `umami`                  | Web analytics                                                                    | `umami.hoohoot.org`           |

## Notes

- App endpoints are checked by Gatus. An HTTPRoute opts in with the
  `gatus.home-operations.com/enabled: "true"` annotation; `gatus-sidecar` then
  generates an endpoint expecting a 200 on the route's **first** hostname and
  **first** non-regex path match. Override the path (`""` for the bare host) with
  `gatus.home-operations.com/endpoint`. Other hostnames go in
  `gatus/app/config/config.yaml`. Endpoint names are the HTTPRoute names and must be
  unique across namespaces. `AppEndpointDown` fires after 5 minutes of failures.
- Grafana is exposed externally (`external` gateway) and authenticated via Authentik (OIDC).
- `vmagent` uses `promscrape.streamParse` to limit memory usage when scraping the API server.
- `kube-proxy` is disabled in the scrape (Cilium replaces kube-proxy).
- Logs enter through `vector-aggregator` only. LAN hosts that are not in the
  cluster reach it on the `vector-ingest` LoadBalancer (`192.168.42.49`); the
  NTP Pi ships its journal there with Vector (`ansible/roles/vector`).
