#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

token="$(kubectl -n expense get secret backend-secrets -o jsonpath='{.data.DEBUG_TOKEN}' | base64 -d)"
[ "${#token}" -ge 8 ] || { echo "Set DEBUG_TOKEN (8+ chars) in scripts/secrets.env and run scripts/create-secrets.sh first."; exit 1; }

say "Enabling the debug API (backend.debugApi=true)"
helm upgrade expense "$REPO_ROOT/helm/charts/expense" -n expense --reuse-values --set backend.debugApi=true --wait --timeout 10m

pod="$(kubectl -n expense get pods -l app.kubernetes.io/name=backend -o jsonpath='{.items[0].metadata.name}')"
say "Making every DB query fail on $pod only"
kubectl -n expense port-forward "pod/$pod" 18080:8080 >/dev/null 2>&1 &
pf=$!
trap 'kill $pf 2>/dev/null || true' EXIT
sleep 3
curl --fail-with-body -X POST http://127.0.0.1:18080/api/debug/db \
  -H "X-Debug-Token: $token" -H 'Content-Type: application/json' -d '{"rate": 1}'
echo
echo "$pod" > "$DRILLS_DIR/06-one-pod-not-ready/.pod"
echo "Readiness now fails on $pod: it leaves the Service endpoints and the frontend keeps working."
