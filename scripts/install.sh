#!/usr/bin/env bash
# Part 2, the class sequence. Every step is idempotent (helm upgrade --install)
# and the script stops at the first error.
#
#   scripts/install.sh <app-repos-dir> <tag>      # build + push images, then install
#   SKIP_BUILD=1 scripts/install.sh "" <tag>      # images for <tag> already in ECR
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

[ "$#" -eq 2 ] || die "usage: $0 <app-repos-dir> <tag>   (SKIP_BUILD=1 to reuse pushed images)"
APPS_DIR="$1"
TAG="$2"

need aws terraform kubectl helm jq envsubst

# ---- 0. Cluster access and Part 1 acceptance ---------------------------------
log "0. Cluster access"
eval "$(tf_out '.update_kubeconfig_command.value')"
kubectl get nodes
kubectl -n kube-system rollout status deploy/aws-load-balancer-controller --timeout=120s
kubectl -n kube-system rollout status deploy/metrics-server --timeout=120s
kubectl get crd targetgroupbindings.elbv2.k8s.aws
kubectl get storageclass gp3

# ---- 1. Images ---------------------------------------------------------------
if [ "${SKIP_BUILD:-0}" = "1" ]; then
  log "1. Skipping image build (SKIP_BUILD=1), using tag $TAG"
else
  log "1. Build and push images ($TAG)"
  "$REPO_ROOT/scripts/build-push.sh" "$APPS_DIR" "$TAG"
fi

# ---- 2. Generated values -----------------------------------------------------
log "2. Generate values"
"$REPO_ROOT/scripts/generate-values.sh" "$TAG"

# ---- 3. Namespaces -----------------------------------------------------------
log "3. Namespaces"
for ns in monitoring expense; do
  kubectl create namespace "$ns" --dry-run=client -o yaml | kubectl apply -f -
done

# ---- 4. Secrets --------------------------------------------------------------
log "4. Secrets"
"$REPO_ROOT/scripts/create-secrets.sh"

# ---- 5. kube-prometheus-stack (first: it installs the CRDs) -------------------
URL_PROMETHEUS="$(tf_out '.urls.value.prometheus')"
URL_ALERTMANAGER="$(tf_out '.urls.value.alertmanager')"
URL_GRAFANA="$(tf_out '.urls.value.grafana')"
URL_APP="$(tf_out '.urls.value.frontend')"

log "5. kps (kube-prometheus-stack $KPS_CHART_VERSION)"
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts --force-update
helm repo update prometheus-community
helm upgrade --install kps prometheus-community/kube-prometheus-stack \
  --version "$KPS_CHART_VERSION" -n monitoring \
  -f "$REPO_ROOT/helm/values/kps.yaml" \
  -f "$GEN_DIR/kps-scrape.yaml" \
  --set "prometheus.prometheusSpec.externalUrl=$URL_PROMETHEUS" \
  --set "alertmanager.alertmanagerSpec.externalUrl=$URL_ALERTMANAGER" \
  --set "grafana.grafana\.ini.server.root_url=$URL_GRAFANA" \
  --wait --timeout 10m

# ---- 6. blackbox exporter ----------------------------------------------------
log "6. blackbox ($BLACKBOX_CHART_VERSION)"
helm upgrade --install blackbox prometheus-community/prometheus-blackbox-exporter \
  --version "$BLACKBOX_CHART_VERSION" -n monitoring \
  -f "$REPO_ROOT/helm/values/blackbox.yaml" \
  --wait --timeout 5m

# ---- 7. monitoring-extras (TargetGroupBindings + dashboards) ------------------
log "7. monitoring-extras"
helm upgrade --install monitoring-extras "$REPO_ROOT/helm/charts/monitoring-extras" -n monitoring \
  -f "$GEN_DIR/common.yaml" -f "$GEN_DIR/tgb.yaml" \
  --wait --timeout 5m

# ---- 8. The app --------------------------------------------------------------
log "8. expense"
helm upgrade --install expense "$REPO_ROOT/helm/charts/expense" -n expense \
  -f "$GEN_DIR/common.yaml" -f "$GEN_DIR/tgb.yaml" -f "$GEN_DIR/images.yaml" \
  --wait --timeout 10m

# ---- 9. Where to go next -----------------------------------------------------
log "9. Done"
kubectl get targetgroupbindings -A
cat <<EOF

  App:           $URL_APP
  Grafana:       $URL_GRAFANA      (admin IPs only)
  Prometheus:    $URL_PROMETHEUS   (admin IPs only)
  Alertmanager:  $URL_ALERTMANAGER (admin IPs only)

  Grafana admin password:
    kubectl -n monitoring get secret grafana-admin -o jsonpath='{.data.admin-password}' | base64 -d; echo

  Targets take about 30 s to turn healthy in the target groups (2 checks x 15 s).
EOF
