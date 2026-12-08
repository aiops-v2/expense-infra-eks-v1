#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

say "Setting the backend memory limit to 64Mi"
kubectl -n expense set resources deploy/backend -c backend --limits=memory=64Mi --requests=memory=64Mi
kubectl -n expense rollout status deploy/backend --timeout=120s || true
cat <<EOF
Now add load from your laptop:
  k6 run -e BASE_URL=$(terraform -chdir="$REPO_ROOT/terraform" output -json urls | jq -r .frontend) -e PROFILE=steady "$REPO_ROOT/loadtest/expense-load.mjs"
EOF
