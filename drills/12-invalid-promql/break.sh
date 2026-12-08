#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

say "Applying a PrometheusRule with a missing closing parenthesis"
cat <<'EOF' | kubectl apply -f - || echo "Rejected by the admission webhook, as expected."
apiVersion: monitoring.coreos.com/v1
kind: PrometheusRule
metadata:
  name: drill-broken-rule
  namespace: expense
  labels:
    release: kps
spec:
  groups:
    - name: drill
      rules:
        - alert: DrillBroken
          expr: rate(http_requests_total{job="backend"}[5m] > 1
          for: 1m
          labels: { severity: warning }
EOF
