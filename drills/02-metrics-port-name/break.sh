#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

say "Renaming port 'metrics' of Service expense/backend to 'http-metrics'"
idx="$(kubectl -n expense get svc backend -o json | jq '.spec.ports | map(.name) | index("metrics")')"
[ "$idx" != "null" ] || { echo "port 'metrics' not found (already broken?)"; exit 1; }
kubectl -n expense patch svc backend --type=json \
  -p "[{\"op\":\"replace\",\"path\":\"/spec/ports/$idx/name\",\"value\":\"http-metrics\"}]"
