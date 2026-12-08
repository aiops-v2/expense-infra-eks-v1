#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

say "Setting the backend CPU limit to 100m"
kubectl -n expense set resources deploy/backend -c backend --limits=cpu=100m --requests=cpu=100m
kubectl -n expense rollout status deploy/backend --timeout=180s
cat <<EOF
Now run the spike profile:
  k6 run -e BASE_URL=$(terraform -chdir="$REPO_ROOT/terraform" output -json urls | jq -r .frontend) -e PROFILE=spike "$REPO_ROOT/loadtest/expense-load.mjs"
EOF
