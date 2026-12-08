# Alertmanager secrets

Alertmanager never sees the Slack webhook or the SMTP password in its config. They live in the Secret
`alertmanager-secrets` (namespace `monitoring`), which `monitoring/values/kps.yaml` mounts into the pod:

```yaml
alertmanager:
  alertmanagerSpec:
    secrets: [alertmanager-secrets]   # -> /etc/alertmanager/secrets/alertmanager-secrets/<key>
```

| Key | Read by | Config line |
| --- | --- | --- |
| `slack-webhook-url` | both Slack receivers | `api_url_file: /etc/alertmanager/secrets/alertmanager-secrets/slack-webhook-url` |
| `smtp-password` | the email receiver (critical alerts) | `auth_password_file: /etc/alertmanager/secrets/alertmanager-secrets/smtp-password` |

Both `*_file` options are supported by the Alertmanager the pinned chart ships (v0.35.1, see `../versions.md`).
Alertmanager reads the files when it loads its config, so the values never appear in the Alertmanager UI's
"Status > Config" page, in `kubectl get secret alertmanager-kps-alertmanager`, or in Git.

## Create it (before `helm install kps`)

```bash
kubectl create namespace monitoring
kubectl -n monitoring create secret generic alertmanager-secrets \
  --from-literal=slack-webhook-url='<Slack incoming webhook URL>' \
  --from-literal=smtp-password='<Gmail app password for the sender account>'
```

Create it before installing the chart: the Alertmanager pod mounts it and stays `ContainerCreating` until it exists.

## Change a value

```bash
kubectl -n monitoring create secret generic alertmanager-secrets \
  --from-literal=slack-webhook-url='<new URL>' --from-literal=smtp-password='<app password>' \
  --dry-run=client -o yaml | kubectl apply -f -
```

The kubelet updates the mounted files within about a minute; Alertmanager's config reloader picks up the
change. If notifications still use the old value, restart it:
`kubectl -n monitoring rollout restart statefulset alertmanager-kps-alertmanager`.

## Routing (kps.yaml `alertmanager.config`)

| Alert | Receiver |
| --- | --- |
| `Watchdog`, `InfoInhibitor` | `null` (never notified) |
| `severity="critical"` | Slack `#aiops-alerts` + email |
| everything else | Slack `#aiops-alerts` |

A critical alert inhibits the warning with the same `alertname` and `namespace`.

## Check

```bash
kubectl -n monitoring exec alertmanager-kps-alertmanager-0 -c alertmanager -- \
  ls /etc/alertmanager/secrets/alertmanager-secrets/      # slack-webhook-url  smtp-password
kubectl -n monitoring logs alertmanager-kps-alertmanager-0 -c alertmanager | grep -i -E 'error|notify'
```

`notify ... 404` from Slack means a wrong or revoked webhook URL; `535 ... Username and Password not accepted`
from Gmail means the app password is wrong (use an app password, not the account password).
