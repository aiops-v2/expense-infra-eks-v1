# expense-infra-eks-v1

The expense app on EKS. Two parts:

| Part | Folder | What |
| --- | --- | --- |
| 1 | `terraform/` | VPC, EKS, add-ons, AWS Load Balancer Controller, metrics-server, **one Terraform-owned ALB** (listeners, rules, 4 IP target groups, ACM cert, Route 53 records), and the workstation `expense-ws` |
| 2 | `helm/`, `scripts/` | Monitoring stack and the app; pods join the target groups through `TargetGroupBinding` objects |

## How traffic flows

```text
ALB -> HTTPS listener -> host rule -> target group -> pod IP:containerPort
                                            ^
                       Load Balancer Controller keeps it in sync with the
                       Service's EndpointSlices (TargetGroupBinding, Part 2)
```

| Hostname | Target group | Container port | Who can open it |
| --- | --- | --- | --- |
| `expense.<domain>` | `expense-frontend` | 80 | everyone |
| `grafana.<domain>` | `expense-grafana` | 3000 | `admin_cidrs` only |
| `prometheus.<domain>` | `expense-prometheus` | 9090 | `admin_cidrs` only |
| `alertmanager.<domain>` | `expense-alertmanager` | 9093 | `admin_cidrs` only |

Sub-domains come from `var.hostnames`. If one of these names already exists in the hosted zone, `apply` fails on that record: delete the old record in Route 53 and re-run `apply`.

Unknown hosts, and the monitoring hosts from other IPs, get a `404 unknown host`. `http://` redirects to `https://` with a 301.
The routing table lives in one place: `local.routes` in [terraform/locals.tf](terraform/locals.tf).

## Prerequisites

- Laptop: **Terraform >= 1.10 and AWS CLI v2 only.** No helm or kubectl needed: Terraform's helm provider has Helm built in
  (its repo cache lives under `terraform/.terraform/helm/`), and kubectl, helm and k9s are on the workstation.
  The AWS CLI is required: the kubernetes/helm providers get their cluster token with `aws eks get-token`.
- An existing Route 53 **public** hosted zone
- Run Terraform **from the laptop** as the IAM principal you put in `admin_principal_arn`. The kubernetes/helm providers log in with it, and the laptop's public IP must be in `admin_cidrs`: the public EKS API answers only those CIDRs.
- The JoinDevOps practice AMI for the workstation (`workstation_ami_name`, `workstation_ami_owner`).

Images come from **Docker Hub** (built and pushed elsewhere). Nodes sit in private subnets and pull
through the NAT gateway: public images need nothing, private repos need an image pull secret (manual install doc).
Anonymous pulls are rate-limited per IP and all nodes share the NAT IP: fine for a class; on `toomanyrequests`,
use a pull secret with a Docker Hub login.

## Run Part 1

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars   # fill in region, domain, admin ARN, admin_cidrs, AMI
terraform init
terraform apply                                 # about 15-20 min
terraform output -raw next_steps
```

`terraform.tfvars.example`, workstation part:

```hcl
workstation_ami_name  = "Redhat-9-DevOps-Practice*" # name or pattern, most recent match wins
workstation_ami_owner = "973714476881"              # account that owns the AMI
# workstation_user     = "ec2-user"                 # default login user of the AMI
# workstation_key_name = null                       # EC2 key pair; null for password login
# enable_workstation   = false                      # skip the workstation entirely
# additional_admin_principal_arns = ["arn:aws:iam::<acct>:role/<name>"]  # more cluster admins
```

## Cluster access

| Who | Endpoint | Allowed by |
| --- | --- | --- |
| Laptop (Terraform, kubectl) | public | its IP in `admin_cidrs` + `admin_principal_arn` (or `additional_admin_principal_arns`) access entry |
| Workstation `expense-ws` | private (inside the VPC) | 443 from `expense-ws-sg` on the cluster SG + `expense-ws-role` access entry |

Every admin gets `AmazonEKSClusterAdminPolicy` at cluster scope; `enable_cluster_creator_admin_permissions = false`,
so access is exactly what the variables say.

## Workstation `expense-ws`

An EC2 machine (`t3.micro`, JoinDevOps AMI) in the first public subnet of the cluster VPC, with every tool needed to
work with the cluster. Its private-endpoint access keeps working when your home IP changes.

```bash
terraform output -raw workstation_ssh   # ssh ec2-user@<public ip>   (SSH only from admin_cidrs)
ws-check                                # AWS CLI v2, kubectl, helm, identity, kubectl auth whoami, nodes
```

Userdata (`terraform/templates/workstation.sh.tftpl`, log in `/var/log/workstation-setup.log`) checks each tool and
installs only what is missing or wrong:

| Step | What |
| --- | --- |
| Base packages | `git`, `jq`, `unzip`, `tar`, `bash-completion` |
| AWS CLI v2 | replaces v1 if the AMI has it |
| Static credentials | `~/.aws/credentials` removed for root and `ec2-user`: the instance role is always the identity |
| kubectl | same minor as `cluster_version` (`stable-<minor>.txt`), sha256 verified |
| Helm, k9s | `var.helm_version`, `var.k9s_version` |
| kubeconfig | `aws eks update-kubeconfig` for `ec2-user` |
| Shell | `kubectl`/`helm` completion, `alias k=kubectl`, `AWS_REGION` |
| Lab variables | `/etc/profile.d/expense.sh`: `CLUSTER_NAME`, `AWS_REGION`, `DOMAIN`, `TG_FRONTEND`, `TG_GRAFANA`, `TG_PROMETHEUS`, `TG_ALERTMANAGER` |

A new AMI or userdata does not recreate the machine (`ignore_changes`). Recreate it on purpose with
`terraform apply -replace='aws_instance.workstation[0]'`.

> **Warning:** `expense-ws-role` has **`AdministratorAccess`** (lab decision: no AWS permission debugging on the
> workstation). Anyone who can log in to the workstation is an account admin. Lab account only; destroy after class.

Terraform stays on the laptop. The workstation is part of this state: never run `terraform destroy` on it.

### How login works

`aws eks update-kubeconfig` writes a context whose user runs `aws eks get-token`. Each `kubectl` call gets a
short-lived signed STS token; EKS finds the IAM principal's access entry and grants `AmazonEKSClusterAdminPolicy`.
On the workstation the identity is its instance role: no keys, nothing to configure.

Teaching point: `AdministratorAccess` alone gives **no** Kubernetes access. In API auth mode, Kubernetes
permissions come only from access entries.

| Error | Cause | Fix |
| --- | --- | --- |
| `Unauthorized` on the workstation | Static keys from `aws configure` override the role | `aws sts get-caller-identity` must show `expense-ws-role`; remove `~/.aws/credentials` |
| `Unauthorized` on the laptop | Laptop identity has no access entry | Add its ARN (role ARN, not `assumed-role/...`) to the variables; `apply` |
| `i/o timeout` on the laptop | Laptop IP not in `admin_cidrs` | Use the workstation, or add the IP and `apply` |
| `i/o timeout` on the workstation | 443 rule from `expense-ws-sg` missing on the cluster SG | Check `workstation.tf` |
| `exec plugin: invalid apiVersion` | AWS CLI v1 on the path | `aws --version` must be v2 |

Grafana/Prometheus/Alertmanager hostnames answer only `admin_cidrs` (listener rules), so from the workstation they
return 404: open them in the laptop browser.

## Check it

On the workstation (`ws-check` first), or from the laptop:

```bash
kubectl get nodes                                       # 2 Ready
kubectl describe node | grep -i pods                    # 110: prefix delegation raised the pod limit (17 without it)
kubectl -n kube-system get deploy aws-load-balancer-controller metrics-server
kubectl get sc                                          # gp3 (default)
kubectl get crd targetgroupbindings.elbv2.k8s.aws

terraform output urls
curl -I https://expense.<domain>                        # 503: cert + DNS work, no targets yet
curl -I http://expense.<domain>                         # 301 -> https
curl -I https://grafana.<domain>                        # 503 from an admin IP, 404 from any other IP (and from the workstation)
env | grep TG_                                          # workstation: 4 target group ARNs
```

In the console, the 4 target groups exist with 0 targets until Part 2 runs.

## Part 2: app + monitoring with Helm

| Release | Namespace | Chart | Contents |
| --- | --- | --- | --- |
| `kps` | `monitoring` | `prometheus-community/kube-prometheus-stack` | Operator + CRDs, Prometheus, Alertmanager, Grafana, node-exporter, kube-state-metrics |
| `blackbox` | `monitoring` | `prometheus-community/prometheus-blackbox-exporter` | probes: ALB, TLS, redirect, in-cluster Services |
| `monitoring-extras` | `monitoring` | [helm/charts/monitoring-extras](helm/charts/monitoring-extras) | 3 TargetGroupBindings, 3 dashboards (folder "Expense App") |
| `expense` | `expense` | [helm/charts/expense](helm/charts/expense) | MySQL (+ mysqld-exporter), backend, frontend (+ nginx-exporter), ServiceMonitors, PrometheusRule, frontend TargetGroupBinding, PDBs |

**Install order matters:** `kps` first, because it installs the CRDs. Installing `expense` first fails with
`no matches for kind "ServiceMonitor"` (show it once in class).

### Extra prerequisites

kubectl, helm, docker (with buildx), jq, envsubst (gettext), and checkouts of
`expense-frontend-v1`, `expense-backend-v1`, `expense-mysql-v1` side by side in one folder,
at the tag you deploy (`git checkout session-01`). The Dockerfiles live in this repo under
[docker/](docker/), so the app repos need no changes.

### Run

```bash
cp scripts/secrets.env.example scripts/secrets.env    # fill in; git-ignored
scripts/install.sh ~/src session-01                   # ~/src holds the 3 app repos
# images already pushed for that tag:
SKIP_BUILD=1 scripts/install.sh "" session-01
```

[scripts/install.sh](scripts/install.sh) does, in order: kubeconfig + Part 1 checks → `build-push.sh`
→ `generate-values.sh` (writes git-ignored `helm/generated/*.yaml` from `terraform output`) →
namespaces → `create-secrets.sh` → `kps` → `blackbox` → `monitoring-extras` → `expense`, then prints the URLs.

| Secret | Namespace | Keys |
| --- | --- | --- |
| `mysql-credentials` | expense | `MYSQL_ROOT_PASSWORD`, `DB_USER`, `DB_PASSWORD`, `EXPORTER_PASSWORD` |
| `mysql-exporter-cnf` | expense | `.my.cnf` |
| `backend-secrets` | expense | `JWT_SECRET`, `DEBUG_TOKEN` (the backend refuses to start without a 32+ char `JWT_SECRET`) |
| `grafana-admin` | monitoring | `admin-user`, `admin-password` |
| `alertmanager-secrets` | monitoring | `slack-webhook-url`, `smtp-password` |

**MySQL initialises once.** The initdb script ([mysql-initdb-configmap.yaml](helm/charts/expense/templates/mysql-initdb-configmap.yaml))
creates the app and exporter users and applies the migrations **only when the volume is empty**.
Changing passwords or the script later does nothing to an existing volume: run `uninstall.sh` (it deletes the PVCs) and install again.

### Check it

```bash
kubectl get pods -A                         # mysql-0 2/2, frontend 2/2, backend 1/1
kubectl get targetgroupbindings -A          # 4 bindings
```

- `https://expense.<domain>` works, adding an expense works, `http://` redirects.
- From an admin IP, Grafana / Prometheus / Alertmanager open on their hostnames; from any other IP they return 404.
- Prometheus → Targets: `serviceMonitor/expense/{backend,frontend,mysql}`, kubelet, cAdvisor, apiserver,
  coredns, node-exporter, kube-state-metrics, blackbox. No etcd/scheduler/controller-manager/kube-proxy targets (disabled on EKS).
- Grafana → folder "Expense App": *Expense / Panel types*, *Expense / Nodes (USE)*, *Expense / Blackbox probes*.

Generated Prometheus config (compare the Operator's jobs with the hand-written `blackbox-public`):

```bash
kubectl -n monitoring get secret prometheus-kps-prometheus -o jsonpath='{.data.prometheus\.yaml\.gz}' | base64 -d | gunzip | less
```

### Load test

```bash
k6 run -e BASE_URL=https://expense.<domain> -e PROFILE=smoke  loadtest/expense-load.mjs   # 1 VU, 1 min
k6 run -e BASE_URL=https://expense.<domain> -e PROFILE=steady loadtest/expense-load.mjs   # 20 VUs, 10 min
k6 run -e BASE_URL=https://expense.<domain> -e PROFILE=spike  loadtest/expense-load.mjs   # 0 -> 100 VUs
k6 run -e BASE_URL=https://expense.<domain> -e PROFILE=mixed  loadtest/expense-load.mjs   # 30 VUs, ~10 % invalid (400)
```

Each VU signs up its own `k6-*@lab.local` user, then lists and creates expenses.

### Drills

12 break/restore drills in [drills/](drills/README.md).

### Upgrading kube-prometheus-stack

Helm installs CRDs on the first install but **never upgrades them**. Before raising `KPS_CHART_VERSION`
in [scripts/versions.env](scripts/versions.env), apply the new CRDs by hand:

```bash
helm show crds prometheus-community/kube-prometheus-stack --version <new> | kubectl apply --server-side --force-conflicts -f -
```

### Static checks

```bash
scripts/check-static.sh
```

Runs `helm lint`, renders all 4 releases with [helm/examples](helm/examples), extracts the PrometheusRule and
Alertmanager config, then runs `promtool check rules` + `promtool test rules` ([tests/rules](tests/rules)),
`amtool check-config`, `kubeconform -strict` (with the CRDs-catalog schemas), the dashboard JSON / datasource
checks, `bash -n` on every script and the secret/ARN grep. Missing tools are reported as SKIPPED.

## Cost: destroy after every class

Control plane + 2 × t3.medium (Spot) + 1 NAT gateway + ALB + workstation (t3.micro on-demand, 20 GB gp3) ≈ **USD 0.31/hour**, plus 17 GiB of gp3 for Part 2.
Check current prices for your region before class.

```bash
scripts/uninstall.sh                  # TargetGroupBindings first, then kps/blackbox, then the PVCs
cd terraform && terraform destroy     # from the laptop; removes the workstation too
```

Afterwards, check the console for leftover EBS volumes.

## Versions (pinned at build time, 2026-11-28)

| Item | Version |
| --- | --- |
| Kubernetes (EKS) | `1.37` (`var.cluster_version`) |
| terraform-aws-modules/eks | `~> 21.0` |
| terraform-aws-modules/vpc | `~> 6.0` |
| aws / kubernetes / helm providers | `~> 6.0` / `~> 3.0` / `~> 3.0` |
| aws-load-balancer-controller chart | `3.7.0` (`var.lb_controller_chart_version`) |
| metrics-server chart | `3.14.0` (`var.metrics_server_chart_version`) |
| Workstation Helm / k9s | `v4.3.3` / `v0.60.0` (`var.helm_version`, `var.k9s_version`, 2026-12-08); kubectl follows `cluster_version` |
| kube-prometheus-stack chart | `94.2.0` (Operator v0.95.2, Alertmanager v0.35.1) |
| prometheus-blackbox-exporter chart | `12.0.0` |
| mysqld-exporter / nginx-prometheus-exporter | `v0.21.0` / `1.5.3` |
| Base images | `mysql:8.4.13`, `node:24.22.3-alpine`, `nginx:1.30.8-alpine` |

Changing the controller version means replacing [terraform/policies/aws-load-balancer-controller.json](terraform/policies/aws-load-balancer-controller.json) with the file for that release:

```bash
curl -o terraform/policies/aws-load-balancer-controller.json \
  https://raw.githubusercontent.com/kubernetes-sigs/aws-load-balancer-controller/v<VERSION>/docs/install/iam_policy.json
```

## Class drills (Part 1 pieces)

- **Pod limit:** compare `kubectl describe node | grep -i pods` with and without `ENABLE_PREFIX_DELEGATION`.
- **SG lesson:** remove one `aws_vpc_security_group_ingress_rule.nodes_from_alb` rule. The matching target group goes `unhealthy` ("Request timed out"). Pods use the node ENI's security groups, so the ALB must be allowed in on the container port.
- **Health-check lesson:** set Prometheus's `health` to `/`. Prometheus answers 302, the target goes unhealthy, and the ALB returns 502.
