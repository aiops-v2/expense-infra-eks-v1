#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

kubectl -n expense exec mysql-0 -c mysql -- rm -f /var/lib/mysql/fill.bin
kubectl -n expense exec mysql-0 -c mysql -- df -h /var/lib/mysql
