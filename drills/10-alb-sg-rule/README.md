# Drill 10: Remove the ALB → node rule on port 3000

**Break:** delete the ALB → node security group rule for port 3000 (Grafana's container
port) on both the node SG and the cluster primary SG. This changes AWS outside Terraform
on purpose (drift).

**Expected:** the `expense-grafana` target group goes **unhealthy** ("Request timed out"),
`https://grafana.<domain>` answers 502/504 from the ALB. `probe_success` stays 1 for the
app: only port 3000 is affected. No Prometheus alert fires for it: Prometheus scrapes
Grafana from inside the cluster.

**Watch:** EC2 console → Target groups → `expense-grafana` → Targets.

**Restore:** `restore.sh` runs `terraform plan`/`apply -target` so you review the
re-created rules before they are applied.
