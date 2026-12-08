#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

repo="$(kubectl -n expense get deploy backend -o jsonpath='{.spec.template.spec.containers[?(@.name=="backend")].image}')"
repo="${repo%:*}"
say "Setting image $repo:does-not-exist"
kubectl -n expense set image deploy/backend backend="$repo:does-not-exist"
