#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

mysql_node="$(kubectl -n expense get pod mysql-0 -o jsonpath='{.spec.nodeName}')"
node="$(kubectl get nodes -o jsonpath='{.items[*].metadata.name}' | tr ' ' '\n' | grep -vx "$mysql_node" | head -1)"
[ -n "$node" ] || { echo "need at least 2 nodes"; exit 1; }
echo "$node" > "$DRILLS_DIR/08-node-drain/.node"
say "Draining $node (not the MySQL node $mysql_node)"
kubectl drain "$node" --ignore-daemonsets --delete-emptydir-data --timeout=300s
