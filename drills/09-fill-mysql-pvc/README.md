# Drill 9: Fill the MySQL volume

**Break:** fill the MySQL PVC to ~50 MiB free.

**Expected alerts:** `KubePersistentVolumeFillingUp` (built-in, critical when < 3 % free,
for 1m) → Slack + email; once MySQL cannot write, `POST /api/expenses` returns 5xx and
`BackendHighErrorRate` / `SLOBurnRateFast` follow under load.

**Watch:** built-in *Kubernetes / Persistent Volumes* dashboard.

**Find the cause:**

```bash
kubectl -n expense exec mysql-0 -c mysql -- df -h /var/lib/mysql
kubectl -n expense logs mysql-0 -c mysql | tail
```
