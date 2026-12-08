#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

say "Patching statefulset prometheus-kps-prometheus: retention 7d -> 1d"
kubectl -n monitoring get statefulset prometheus-kps-prometheus -o jsonpath='{.spec.template.spec.containers[?(@.name=="prometheus")].args}' | tr ',' '\n' | grep retention || true
idx="$(kubectl -n monitoring get statefulset prometheus-kps-prometheus -o json \
  | jq '[.spec.template.spec.containers[] | .name] | index("prometheus")')"
arg="$(kubectl -n monitoring get statefulset prometheus-kps-prometheus -o json \
  | jq --argjson i "$idx" '.spec.template.spec.containers[$i].args | map(startswith("--storage.tsdb.retention.time")) | index(true)')"
kubectl -n monitoring patch statefulset prometheus-kps-prometheus --type=json \
  -p "[{\"op\":\"replace\",\"path\":\"/spec/template/spec/containers/$idx/args/$arg\",\"value\":\"--storage.tsdb.retention.time=1d\"}]"
sleep 10
say "After 10 s:"
kubectl -n monitoring get statefulset prometheus-kps-prometheus -o jsonpath='{.spec.template.spec.containers[?(@.name=="prometheus")].args}' | tr ',' '\n' | grep retention
