# Drill 5: Image tag that does not exist

**Break:** point the backend at a tag that was never pushed.

**Expected alert:** `KubeContainerWaiting` (built-in, warning, **for 1h**, reason
`ImagePullBackOff`). Faster signal in class: `KubeDeploymentRolloutStuck` after the
10-minute progress deadline + 15m.

**Watch:** users are fine again: `maxUnavailable: 0` keeps the old pods.

**Find the cause:**

```bash
kubectl -n expense get pods -l app.kubernetes.io/name=backend
kubectl -n expense describe pod -l app.kubernetes.io/name=backend | grep -A5 Events
```
