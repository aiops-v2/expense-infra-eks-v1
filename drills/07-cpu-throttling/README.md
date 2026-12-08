# Drill 7: Backend CPU limit 100m under load

**Break:** backend CPU limit 100m, then k6 `spike` (100 VUs).

**Expected alerts:** `CPUThrottlingHigh` (built-in, **info**, for 15m: info alerts are
inhibited by `InfoInhibitor` unless a warning fires for the same namespace); p99 goes up
(`BackendHighLatencyP99` after 10m) and `SLOBurnRateFast` if requests start failing.

**Watch:** *Expense / Panel types* → latency p50/p99 and the heatmap; built-in
*Kubernetes / Compute Resources / Pod* → CPU throttling panel.

**Find the cause:**

```promql
sum by (pod) (rate(container_cpu_cfs_throttled_periods_total{namespace="expense", container="backend"}[5m]))
/ sum by (pod) (rate(container_cpu_cfs_periods_total{namespace="expense", container="backend"}[5m]))
```
