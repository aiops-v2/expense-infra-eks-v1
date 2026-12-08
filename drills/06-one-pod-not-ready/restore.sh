#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

token="$(kubectl -n expense get secret backend-secrets -o jsonpath='{.data.DEBUG_TOKEN}' | base64 -d)"
pod_file="$DRILLS_DIR/06-one-pod-not-ready/.pod"
if [ -f "$pod_file" ] && kubectl -n expense get pod "$(cat "$pod_file")" >/dev/null 2>&1; then
  pod="$(cat "$pod_file")"
  kubectl -n expense port-forward "pod/$pod" 18080:8080 >/dev/null 2>&1 &
  pf=$!
  trap 'kill $pf 2>/dev/null || true' EXIT
  sleep 3
  curl --fail-with-body -X POST http://127.0.0.1:18080/api/debug/reset -H "X-Debug-Token: $token" || true
  echo
fi
rm -f "$pod_file"
say "Disabling the debug API again"
helm upgrade expense "$REPO_ROOT/helm/charts/expense" -n expense --reuse-values --set backend.debugApi=false --wait --timeout 10m
