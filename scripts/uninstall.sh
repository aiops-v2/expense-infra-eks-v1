#!/usr/bin/env bash
# Remove Part 2. Order matters. Run this BEFORE Part 1 `terraform destroy`.
#
#   scripts/uninstall.sh                # releases + PVCs
#   scripts/uninstall.sh --delete-crds  # also the monitoring.coreos.com CRDs
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

need kubectl helm

DELETE_CRDS=0
[ "${1:-}" = "--delete-crds" ] && DELETE_CRDS=1

release_exists() { helm status "$1" -n "$2" >/dev/null 2>&1; }

uninstall() { # uninstall <release> <namespace>
  if release_exists "$1" "$2"; then
    helm uninstall "$1" -n "$2" --wait --timeout 5m
  else
    echo "release $2/$1 not installed, skipping"
  fi
}

# 1. TargetGroupBindings first, so the controller deregisters the pod IPs
#    while it still runs and the target groups are left empty.
log "1. expense and monitoring-extras (TargetGroupBindings)"
uninstall expense expense
uninstall monitoring-extras monitoring
kubectl wait --for=delete targetgroupbindings --all -A --timeout=120s 2>/dev/null || true

# 2. Monitoring stack.
log "2. blackbox and kps"
uninstall blackbox monitoring
uninstall kps monitoring

# 3. helm uninstall leaves StatefulSet PVCs behind; their EBS volumes keep billing.
log "3. PVCs (EBS volumes)"
for ns in expense monitoring; do
  if kubectl get namespace "$ns" >/dev/null 2>&1; then
    kubectl delete pvc --all -n "$ns" --wait=true --timeout=180s
  fi
done
echo "Remaining PersistentVolumes (should be none from expense/monitoring):"
kubectl get pv

# 4. Optional: the Operator CRDs (Helm never deletes CRDs).
if [ "$DELETE_CRDS" = "1" ]; then
  log "4. monitoring.coreos.com CRDs"
  kubectl get crd -o name | grep 'monitoring.coreos.com' | xargs -r kubectl delete
else
  log "4. Keeping monitoring.coreos.com CRDs (pass --delete-crds to remove them)"
fi

log "Done. Next: cd terraform && terraform destroy"
