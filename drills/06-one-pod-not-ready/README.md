# Drill 6: One backend pod fails readiness (debug API)

**Break:** turn on the backend's fault-injection API (needs `DEBUG_TOKEN` in
`scripts/secrets.env`), then make every DB query fail on **one** pod. Its
`/api/health/ready` returns 503, the pod goes NotReady and leaves the Service endpoints.

**Expected alert:** `KubePodNotReady` (built-in, warning, for 15m).

**Watch:**
- the frontend **does not** have an unhealthy target: the ALB targets are nginx pods;
  the bad backend pod just stops getting traffic from nginx. (Spec note: the
  "frontend TG shows 1 unhealthy target" variant needs a frontend pod to fail instead.)
- `kubectl -n expense get endpointslices -l kubernetes.io/service-name=backend -o wide`
  shows the pod with `ready: false`.
- users are unaffected; `up{job="backend"}` stays 1 for that pod (metrics still served).

**Find the cause:**

```bash
kubectl -n expense describe pod <pod> | grep -A3 Readiness
kubectl -n expense logs <pod> | tail
```
