#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

avail_kb="$(kubectl -n expense exec mysql-0 -c mysql -- df -Pk /var/lib/mysql | awk 'NR==2 {print $4}')"
fill_mb=$(( avail_kb / 1024 - 50 ))
[ "$fill_mb" -gt 0 ] || { echo "volume already full"; exit 0; }
say "Writing ${fill_mb} MiB to /var/lib/mysql/fill.bin (leaves ~50 MiB free)"
kubectl -n expense exec mysql-0 -c mysql -- dd if=/dev/zero of=/var/lib/mysql/fill.bin bs=1M count="$fill_mb" status=none || true
kubectl -n expense exec mysql-0 -c mysql -- df -h /var/lib/mysql
