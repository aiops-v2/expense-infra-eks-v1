#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

kubectl -n expense delete prometheusrule drill-broken-rule --ignore-not-found
