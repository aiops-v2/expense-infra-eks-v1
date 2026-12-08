# The three monitoring UIs behind the Terraform-owned ALB (step 4).
# Only ${TG_GRAFANA}, ${TG_PROMETHEUS}, ${TG_ALERTMANAGER} are substituted:
#   envsubst '$TG_GRAFANA $TG_PROMETHEUS $TG_ALERTMANAGER' \
#     < monitoring/manifests/targetgroupbindings.yaml.tpl | kubectl apply -f -
# Service names/ports confirmed with `helm template` of the pinned
# kube-prometheus-stack (monitoring/versions.md). The ALB listener rules allow
# these hostnames from admin_cidrs only. No networking: block: Terraform owns
# the security group rules (alb.tf).
apiVersion: elbv2.k8s.aws/v1beta1
kind: TargetGroupBinding
metadata:
  name: grafana
  namespace: monitoring
spec:
  serviceRef:
    name: grafana        # port 80 -> container port 3000
    port: 80
  targetGroupARN: ${TG_GRAFANA}
  targetType: ip
---
apiVersion: elbv2.k8s.aws/v1beta1
kind: TargetGroupBinding
metadata:
  name: prometheus
  namespace: monitoring
spec:
  serviceRef:
    name: kps-prometheus
    port: 9090
  targetGroupARN: ${TG_PROMETHEUS}
  targetType: ip
---
apiVersion: elbv2.k8s.aws/v1beta1
kind: TargetGroupBinding
metadata:
  name: alertmanager
  namespace: monitoring
spec:
  serviceRef:
    name: kps-alertmanager
    port: 9093
  targetGroupARN: ${TG_ALERTMANAGER}
  targetType: ip
