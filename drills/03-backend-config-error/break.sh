#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

say "Setting an empty DB_HOST on deploy/backend (the app refuses to start)"
kubectl -n expense set env deploy/backend DB_HOST=
