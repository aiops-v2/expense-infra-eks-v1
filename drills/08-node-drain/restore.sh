#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

node="$(cat "$DRILLS_DIR/08-node-drain/.node" 2>/dev/null || true)"
[ -n "$node" ] || { echo "no drained node recorded"; exit 1; }
kubectl uncordon "$node"
rm -f "$DRILLS_DIR/08-node-drain/.node"
