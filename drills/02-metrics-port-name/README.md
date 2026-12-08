# Drill 2: Service port renamed `metrics` → `http-metrics`

**Break:** rename the backend Service port `metrics` to `http-metrics`.

**Expected alert:** none at first. The ServiceMonitor still matches the Service, but
`endpoints[].port: metrics` refers to a port *name* that no longer exists, so there is
no target. `BackendDown` follows after 2 minutes.

**Watch:** Prometheus → Status → Service Discovery: the backend endpoints are discovered
but all **dropped**.

**Find the cause:**

```bash
kubectl -n expense get svc backend -o jsonpath='{range .spec.ports[*]}{.name}={.port}{"\n"}{end}'
kubectl -n expense get servicemonitor backend -o jsonpath='{.spec.endpoints[*].port}'; echo
```
