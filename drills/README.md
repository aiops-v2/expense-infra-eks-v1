# Drills

Each drill has `break.sh`, `restore.sh` and a README with the expected alert, the panel
to watch and the `kubectl` command that shows the cause. Run them from the repo root
after `scripts/install.sh`, one at a time, and always run `restore.sh` before the next.

```bash
drills/03-backend-config-error/break.sh
# ... investigate ...
drills/03-backend-config-error/restore.sh
```

| # | Drill |
| --- | --- |
| 01 | [ServiceMonitor without `release: kps`](01-servicemonitor-label/README.md) |
| 02 | [Service port renamed `metrics` → `http-metrics`](02-metrics-port-name/README.md) |
| 03 | [Backend with a broken database setting](03-backend-config-error/README.md) |
| 04 | [Backend memory limit 64Mi under load](04-backend-oom/README.md) |
| 05 | [Image tag that does not exist](05-bad-image-tag/README.md) |
| 06 | [One backend pod fails readiness (debug API)](06-one-pod-not-ready/README.md) |
| 07 | [Backend CPU limit 100m under load](07-cpu-throttling/README.md) |
| 08 | [Drain one node](08-node-drain/README.md) |
| 09 | [Fill the MySQL volume](09-fill-mysql-pvc/README.md) |
| 10 | [Remove the ALB → node rule on port 3000](10-alb-sg-rule/README.md) |
| 11 | [Edit the Prometheus StatefulSet by hand](11-operator-reverts/README.md) |
| 12 | [PrometheusRule with invalid PromQL](12-invalid-promql/README.md) |

Built-in alerts have long `for:` durations (`KubePodCrashLooping` 15m, `KubeContainerWaiting` 1h).
In class, show the pending alert in Prometheus → Alerts while you wait.
