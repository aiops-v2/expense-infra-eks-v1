# Monitoring: pinned versions

Pinned on 2026-12-08: each is the latest stable release on that day (GitHub releases of
`prometheus-community/helm-charts`, Docker Hub tags). Charts were pulled from the OCI registry
`oci://ghcr.io/prometheus-community/charts/<chart>` and their `values.yaml` and templates read to confirm every key
used in `values/*.yaml`.

| Component | Version | Notes |
| --- | --- | --- |
| `prometheus-community/kube-prometheus-stack` | **94.5.0** | Operator v0.95.2, Prometheus v3.16.0, Alertmanager v0.35.1, Grafana chart 14.7.1, kube-state-metrics chart 9.1.1, node-exporter chart 6.0.0 |
| `prometheus-community/prometheus-blackbox-exporter` | **12.1.0** | blackbox_exporter v0.30.0 |
| `prom/mysqld-exporter` | **v0.21.0** | `helm/charts/expense` `exporters.mysqldExporter.tag` |
| `nginx/nginx-prometheus-exporter` | **1.5.4** | `helm/charts/expense` `exporters.nginxExporter.tag` |
| `grafana/k6` | **2.4.0** | `loadtest/k6-job.yaml.tpl`. k6 v2 removed `externally-controlled`, `k6 login`, `--no-summary`: none used by the script |

```bash
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update
# or without a repo: oci://ghcr.io/prometheus-community/charts/kube-prometheus-stack --version 94.5.0
```

## Service names and ports (from `helm template kps ... -f values/kps.yaml`)

| Service (namespace `monitoring`) | Port | Pod port | Used in |
| --- | --- | --- | --- |
| `kps-prometheus` | 9090 (`http-web`) | 9090 | TargetGroupBinding `prometheus` |
| `kps-alertmanager` | 9093 (`http-web`) | 9093 | TargetGroupBinding `alertmanager` |
| `grafana` | 80 (`http-web`) | 3000 (`grafana`) | TargetGroupBinding `grafana` |
| `blackbox-exporter` | 9115 (`http`) | 9115 | `scrape/blackbox-jobs.yaml.tpl` (`blackbox-exporter.monitoring.svc:9115`) |

Other names that come from these values: Secret `alertmanager-kps-alertmanager` (rendered Alertmanager config),
StatefulSets `prometheus-kps-prometheus` and `alertmanager-kps-alertmanager`, Grafana datasource uid `prometheus`
(chart default `grafana.sidecar.datasources.uid`, set explicitly), Alertmanager datasource uid `alertmanager`.

## `--set` keys passed by the install doc (not in `kps.yaml`)

```bash
--set prometheus.prometheusSpec.externalUrl=https://prometheus.$DOMAIN \
--set alertmanager.alertmanagerSpec.externalUrl=https://alertmanager.$DOMAIN \
--set "grafana.grafana\.ini.server.root_url=https://grafana.$DOMAIN"
```

The dot in `grafana.ini` must be escaped (`grafana\.ini`) or Helm reads it as a nested key. Rendered and
checked: `root_url = https://grafana.<domain>` in the `grafana` ConfigMap, `externalUrl` on the `Prometheus` object.

## Alertmanager file-based secrets

Alertmanager v0.35.1 supports both options used in `kps.yaml` (its `docs/configuration.md` at tag v0.35.1):
`slack_configs[].api_url_file` and `email_configs[].auth_password_file` (mutually exclusive with `auth_password`).
No fallback was needed; no secret value is in any file of this repo.

## Values keys checked

Every key in `values/kps.yaml`, `values/kps-blackbox.yaml` and `values/blackbox.yaml` exists in the pinned chart's
`values.yaml`, except these, which are commented out there and confirmed in the templates instead:

| Key | Read by |
| --- | --- |
| `grafana.fullnameOverride` | grafana chart `_helpers.tpl` |
| `grafana.sidecar.dashboards.folderAnnotation` | grafana chart `_pod.tpl` |
| `grafana.sidecar.dashboards.provider.foldersFromFilesStructure` | grafana chart `_config.tpl` |
| `prometheus.prometheusSpec.additionalScrapeConfigsSecret.{enabled,name,key}` | kps `templates/prometheus/prometheus.yaml` |
| `fullnameOverride` (blackbox) | blackbox chart `_helpers.tpl` |

## Retention

`retention: 15d`, `retentionSize: 8GB` on a 10Gi gp3 volume. Same edge rule as VM v1.5: no rule or dashboard
uses a range longer than `[15d]`. 30-day SLO, error budget and SLA belong in Mimir.
