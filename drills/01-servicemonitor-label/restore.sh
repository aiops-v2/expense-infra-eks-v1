#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

kubectl -n expense label servicemonitor backend release=kps --overwrite
