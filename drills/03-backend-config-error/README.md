# Drill 3: Backend with a broken database setting

**Break:** the backend gets an empty `DB_HOST`. Its config check (`src/config.js`) exits at
startup with `config error: DB_HOST is required`, so the new pod goes into **CrashLoopBackOff**.

Why not `DB_HOST=wrong`? The backend connects lazily: with a wrong host it starts fine,
only `/api/health/ready` returns 503. You get a NotReady pod, not a crash loop (try it as a
variant: `kubectl -n expense set env deploy/backend DB_HOST=wrong`).

**Expected alert:** `KubePodCrashLooping` (built-in, warning, **for 15m**) → Slack.

**Surprise:** users are not affected and the blackbox `app_ready` probe stays green. The
Deployment uses `maxUnavailable: 0`, so the old pods keep serving while the new one crashes.
That is the rolling update doing its job. To see `app_ready` fail as well, also delete
the old pods: `kubectl -n expense delete pod -l app.kubernetes.io/name=backend`.

**Find the cause:**

```bash
kubectl -n expense get pods -l app.kubernetes.io/name=backend
kubectl -n expense logs deploy/backend --previous
```
