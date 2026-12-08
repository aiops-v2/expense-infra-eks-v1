#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

echo "Nothing to restore: the Operator already put the StatefulSet back."
echo "To really change retention: edit prometheus.prometheusSpec.retention in helm/values/kps.yaml and re-run step 5 of scripts/install.sh."
