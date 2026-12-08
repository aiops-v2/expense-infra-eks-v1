# expense chart

The 3-tier expense app (MySQL, backend, frontend) on the EKS cluster from `infra-spec-eks-v1.1/1.2`, with the
frontend attached to the Terraform-owned ALB target group through a `TargetGroupBinding`.
By default it installs **no monitoring objects**; the backend's `metrics` port is always exposed. Exporter
sidecars, ServiceMonitors and the PrometheusRule come with two switches, both off by default: see
[Exporters and monitoring](#exporters-and-monitoring-off-by-default).

| Object | Name | Notes |
| --- | --- | --- |
| StatefulSet + headless Service | `mysql` | 1 replica, PVC `data-mysql-0` (gp3, 5Gi) |
| Deployment + Service | `backend` | 2 replicas, ports `http` 8080, `metrics` 9101 |
| Deployment + Service | `frontend` | 2 replicas, port `http` 80, nginx config from ConfigMap `frontend-nginx` |
| TargetGroupBinding | `frontend` | registers frontend pod IPs in `$TG_FRONTEND` |
| PodDisruptionBudget | `backend`, `frontend` | `minAvailable: 1` |

Names are fixed (not prefixed with the release name). Selectors use only `app.kubernetes.io/name`.
One release per namespace.

## App facts

Read from `expense-backend-v1`, `expense-frontend-v1`, `expense-mysql-v1` (Dockerfiles, `src/config.js`,
init script, nginx template) and from the published `joindevops/*:eks-1.0.0` image configs (all linux/amd64,
built from those Dockerfiles). Nothing below is a guess.

| Question | Answer | Used in |
| --- | --- | --- |
| Backend DB env vars | `DB_HOST` (required), `DB_PORT` (default 3306), `DB_NAME` (required), `DB_USER`, `DB_PASSWORD` (required). Also **`JWT_SECRET`** (required, 32+ chars): the backend exits at start without it | `backend.env` (`DB_HOST=mysql`, `DB_NAME=expense`), `backend.secretEnv` (`DB_USER`, `DB_PASSWORD`, `JWT_SECRET`) |
| Backend ports and health | HTTP `PORT` 8080, metrics `METRICS_PORT` 9101 (separate server). Liveness `/api/health/live` (no DB call), readiness `/api/health/ready` (200 if `SELECT 1` answers within 1 s, else 503). Runs as user `node`, drains in-flight requests on SIGTERM | ports, probes |
| How MySQL gets its schema and app user | `/docker-entrypoint-initdb.d/10-expense.sh`, **only on the first start of an empty volume**: creates DB `DB_NAME` (default `expense`), user `DB_USER`/`DB_PASSWORD` with SELECT/INSERT/UPDATE/DELETE, applies migrations 001-005. Needs `MYSQL_ROOT_PASSWORD`, `DB_USER`, `DB_PASSWORD` | `mysql.secretEnv` |
| React build and nginx conf in the frontend image | Build in `/usr/share/nginx/html`. The image renders `/etc/nginx/templates/default.conf.template` into `/etc/nginx/conf.d/default.conf` at start | `frontend.nginx.root`, `frontend.nginx.confPath` |
| How the frontend reaches the backend | The build calls the relative path `/api` (no build-time API URL). The image's own config already proxies `/api/` to `http://backend:8080` (env `BACKEND_HOST`/`BACKEND_PORT`) | ConfigMap `frontend-nginx` |

The image already routes `/api/` correctly for a Service named `backend`. The chart still replaces the config
with ConfigMap `frontend-nginx`, so the routing is visible in one place. Because the ConfigMap file is mounted
read-only, the frontend Deployment sets `NGINX_ENVSUBST_TEMPLATE_DIR=/nonexistent` to turn off the image's
template rendering (otherwise nginx's entrypoint fails writing `default.conf` and the pod crash-loops).

The Secret therefore needs **four** keys: `MYSQL_ROOT_PASSWORD`, `DB_USER`, `DB_PASSWORD`, `JWT_SECRET`.

## Install (workstation)

```bash
kubectl create namespace expense
kubectl -n expense create secret generic mysql-credentials \
  --from-literal=MYSQL_ROOT_PASSWORD='<root password>' \
  --from-literal=DB_USER='<app user>' \
  --from-literal=DB_PASSWORD='<app password>' \
  --from-literal=JWT_SECRET="$(openssl rand -hex 32)"

helm install expense helm/charts/expense -n expense --set targetGroupArn=$TG_FRONTEND
kubectl -n expense get pods -w
```

Passwords must not contain `'` (the MySQL init script puts them into SQL).

Create the Secret **before** the release. Without it (or with a key missing) the pods stay in
`CreateContainerConfigError`: show this once in class and read the error with `kubectl -n expense describe pod`.

First install: `mysql-0` initialises the schema on its empty volume (about a minute). The backend stays
0/1 Ready until MySQL answers, then the frontend pods register in the target group.

## Check

```bash
kubectl -n expense get pods,pvc,svc,targetgroupbinding
# mysql-0 1/1, backend 2 x 1/1, frontend 2 x 1/1; PVC data-mysql-0 Bound (gp3)

kubectl -n expense run curl --rm -it --restart=Never --image=curlimages/curl -- \
  sh -c 'curl -s backend:8080/api/health/ready; echo; curl -sI frontend/ | head -1'
# {"status":"ok",...} and HTTP/1.1 200 OK

aws elbv2 describe-target-health --target-group-arn $TG_FRONTEND \
  --query 'TargetHealthDescriptions[].[Target.Id,TargetHealth.State]' --output table
# 2 pod IPs, healthy

curl -I https://expense.$DOMAIN      # 200
```

Then open `https://expense.<domain>`, sign up, add an expense, refresh the page. Delete `mysql-0`
(`kubectl -n expense delete pod mysql-0`): it comes back on the same EBS volume and the expense is still there.

## Upgrade

```bash
helm upgrade expense helm/charts/expense -n expense --set targetGroupArn=$TG_FRONTEND --set images.backend.tag=<new>
helm history expense -n expense
helm rollback expense <rev> -n expense
```

A change to the nginx ConfigMap rolls the frontend pods: the pod template carries a `checksum/nginx-config`
annotation, because `subPath` mounts never update in place.

## Uninstall

```bash
helm uninstall expense -n expense            # TargetGroupBinding removed with the release; targets deregister
kubectl -n expense delete pvc data-mysql-0   # frees the EBS volume
kubectl delete namespace expense
```

`helm uninstall` does **not** delete the PVC `data-mysql-0` (StatefulSet volume claims outlive the release).
Delete it by hand to free the EBS volume. Deleting it also means the image's init script runs again on the next
install (new users, empty schema). Keeping it means the next install reuses the old data and **ignores** changed
`DB_USER`/`DB_PASSWORD` values in the Secret.

Do all of this before `terraform destroy`.

## Exporters and monitoring (off by default)

Two switches, both `false` by default, so a release installed without them renders exactly the objects above:

| Switch | Adds | Needs first |
| --- | --- | --- |
| `exporters.enabled` | `mysqld-exporter` sidecar in `mysql-0` (port `metrics` 9104), `nginx-exporter` sidecar in each frontend pod (port `metrics` 9113, reads `stub_status` on `127.0.0.1:8081`), the `metrics` ports on Services `mysql` and `frontend` | MySQL user `exporter` and Secret `mysql-exporter-cnf` (below) |
| `monitoring.enabled` | ServiceMonitor `backend` (and `frontend`, `mysql` when exporters are on), PrometheusRule `expense-rules`, all labelled `release: kps` | kube-prometheus-stack installed (its CRDs) |

With `monitoring.enabled` and exporters off, only the backend ServiceMonitor renders, and `MySQLDown` / `NginxDown`
are left out of the rules (NOTES says so), so monitoring can be turned on in two steps.

### Exporters: the MySQL user and the `.my.cnf` Secret

The chart does **not** create the MySQL `exporter` user: `data-mysql-0` is already initialised, so the image's
init scripts won't run again. Create it once (the password must not contain `'` or `\`):

```bash
EXPORTER_PASSWORD="$(openssl rand -hex 16)"
kubectl -n expense exec -i mysql-0 -c mysql -- sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql -uroot' <<EOF
CREATE USER IF NOT EXISTS 'exporter'@'127.0.0.1' IDENTIFIED BY '${EXPORTER_PASSWORD}' WITH MAX_USER_CONNECTIONS 3;
GRANT PROCESS, REPLICATION CLIENT, SELECT ON *.* TO 'exporter'@'127.0.0.1';
EOF

kubectl -n expense create secret generic mysql-exporter-cnf --from-file=.my.cnf=/dev/stdin <<EOF
[client]
user=exporter
password=${EXPORTER_PASSWORD}
host=127.0.0.1
port=3306
EOF
unset EXPORTER_PASSWORD
```

`host=127.0.0.1` (not `localhost`): the sidecar shares the pod's network, so it reaches MySQL over TCP on
loopback. `localhost` would make the client look for a unix socket the sidecar doesn't have. The user is
`'exporter'@'127.0.0.1'` for the same reason.

### Turn them on

```bash
helm upgrade expense helm/charts/expense -n expense --reuse-values --set exporters.enabled=true
helm upgrade expense helm/charts/expense -n expense --reuse-values --set monitoring.enabled=true
```

Check in Prometheus → Status → Targets: `serviceMonitor/expense/backend/0`, `.../frontend/0`, `.../mysql/0` up.

| Value | Default | Used in |
| --- | --- | --- |
| `monitoring.slo.availability` | `0.995` | `slo:availability:objective` |
| `monitoring.slo.latency` | `0.99` | `slo:latency:objective` |
| `monitoring.slo.latencyThresholdSeconds` | `"0.5"` | `le="0.5"` in the latency SLI; must be one of the backend's histogram buckets (0.01 ... 0.5, 1, 2, 5) |

The rules live in [rules/expense-rules.yaml](rules/expense-rules.yaml), read with `.Files.Get` (not templated), so
`{{ $labels.pod }}` reaches Prometheus as is. Unit tests: `monitoring/tests/expense-rules-test.yml`.

## Troubleshooting

| Symptom | Cause | Command |
| --- | --- | --- |
| `Error: ... targetGroupArn` on install | `--set targetGroupArn` missing or `$TG_FRONTEND` empty | `echo $TG_FRONTEND` |
| `CreateContainerConfigError` | Secret or a key missing | `kubectl -n expense describe pod` |
| `ImagePullBackOff` | Wrong repo/tag, private repo, Docker Hub rate limit | `kubectl -n expense describe pod` |
| `exec format error` in logs | Image not linux/amd64 | Rebuild with `--platform linux/amd64` |
| Backend exits at start: `JWT_SECRET ...` | `JWT_SECRET` missing or under 32 characters | `kubectl -n expense logs deploy/backend` |
| Backend 0/1 Ready | MySQL not ready yet, wrong health path or DB env names, or the PVC holds users from an older Secret | `kubectl -n expense logs deploy/backend` |
| Backend logs `Access denied for user` | The Secret changed after `data-mysql-0` was initialised | delete the PVC and reinstall (see Uninstall) |
| PVC Pending forever | No pod scheduled yet (WaitForFirstConsumer), or EBS CSI not running | `kubectl get pvc,events -n expense` |
| Frontend `CrashLoopBackOff`, log mentions `default.conf` | The image's template rendering tried to write over the ConfigMap file | check `NGINX_ENVSUBST_TEMPLATE_DIR` in the frontend Deployment |
| Targets `unhealthy` "Request timed out" | Node SG missing port 80 from the ALB SG | Terraform `alb.tf` node SG rules |
| Site loads, `/api` returns 502 | nginx can't reach `backend` (backend not Ready, wrong port in the ConfigMap) | `kubectl -n expense get endpointslices` |
| `helm upgrade ... monitoring.enabled=true`: `no matches for kind "ServiceMonitor"` | kube-prometheus-stack (its CRDs) not installed yet | `kubectl get crd servicemonitors.monitoring.coreos.com` |
| ServiceMonitor exists, no target in Prometheus | Label `release: kps` missing/different, or the Service has no port named `metrics` | `kubectl -n expense get servicemonitor -o yaml`, `kubectl -n expense get svc -o wide` |
| `mysql-0` 1/2, `mysqld-exporter` not Ready | Secret `mysql-exporter-cnf` missing, or `Access denied for user 'exporter'` | `kubectl -n expense logs mysql-0 -c mysqld-exporter` |
| `MySQLDown` fires although MySQL works | `mysql_up` is 0: exporter user/password/host in `.my.cnf` wrong | same as above |

## Static checks

```bash
ARN=arn:aws:elasticloadbalancing:us-east-1:111111111111:targetgroup/expense-frontend/0123456789abcdef
helm lint helm/charts/expense --set targetGroupArn=$ARN
helm template expense helm/charts/expense -n expense --set targetGroupArn=$ARN   # 10 objects
helm template expense helm/charts/expense -n expense                              # fails: set targetGroupArn ...
```
