# Drill 1: ServiceMonitor without `release: kps`

**Break:** remove the `release: kps` label from the backend ServiceMonitor.

**Expected alert:** none. The Prometheus object only selects ServiceMonitors with
`release: kps`, so this one is silently ignored and its targets vanish. (After the
old series go stale, `BackendDown` fires after 2 minutes: `absent(up{job="backend"} == 1)`.)

**Watch:** Prometheus → Status → Targets (the `serviceMonitor/expense/backend/0` pool is gone);
*Expense / Panel types* goes empty.

**Find the cause** by walking the chain of label matches:

```bash
kubectl -n monitoring get prometheus kps-prometheus -o jsonpath='{.spec.serviceMonitorSelector}'; echo
kubectl -n expense get servicemonitor --show-labels
```
