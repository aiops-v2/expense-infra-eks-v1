#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

say "Removing label release=kps from ServiceMonitor expense/backend"
kubectl -n expense label servicemonitor backend release-
echo "Within ~1 min serviceMonitor/expense/backend/0 disappears from Prometheus Targets. No error anywhere."
