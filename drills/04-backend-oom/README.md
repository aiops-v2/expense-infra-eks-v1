# Drill 4: Backend memory limit 64Mi under load

**Break:** backend memory limit 64Mi, then k6 `steady` or `spike`.

**Expected alert:** `ExpensePodOOMKilled` (custom, warning, immediate) and, just before it,
`ExpenseContainerMemoryNearLimit` (custom, 5m).

**Watch:** *Expense / Panel types* → "Backend pods side by side" (Restarts turns red);
built-in *Kubernetes / Compute Resources / Pod* → memory against the limit line.

**Find the cause:**

```bash
kubectl -n expense describe pod -l app.kubernetes.io/name=backend | grep -A3 'Last State'
# Last State: Terminated  Reason: OOMKilled  Exit Code: 137
```
