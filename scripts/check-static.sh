#!/usr/bin/env bash
# Static checks for Part 2 (no cluster needed). Tools that are not installed
# are reported as SKIPPED, never silently ignored.
#
#   scripts/check-static.sh
#
# Optional tools: kubeconform, promtool, amtool (put them on PATH to run those checks).
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

need helm python3

OUT="$REPO_ROOT/tests/.rendered"
RULES_OUT="$REPO_ROOT/tests/rules/.rendered"
mkdir -p "$OUT" "$RULES_OUT"
EX="$REPO_ROOT/helm/examples"
FAIL=0
pass() { printf '  PASS     %s\n' "$*"; }
skip() { printf '  SKIPPED  %s\n' "$*"; }
fail() { printf '  FAIL     %s\n' "$*"; FAIL=1; }

log "helm lint (own charts)"
for chart in monitoring-extras expense; do
  if helm lint "$REPO_ROOT/helm/charts/$chart" \
      -f "$EX/common.yaml.example" -f "$EX/tgb.yaml.example" -f "$EX/images.yaml.example" >/dev/null; then
    pass "helm lint $chart"
  else
    fail "helm lint $chart"
  fi
done

log "helm template (all 4 releases, example values)"
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts --force-update >/dev/null
helm repo update prometheus-community >/dev/null
APP_HOST=expense.example.com envsubst '${APP_HOST}' < "$REPO_ROOT/helm/values/kps-scrape.yaml.tpl" > "$OUT/kps-scrape.yaml"
render() { # render <name> <helm template args...>
  local name="$1"; shift
  if helm template "$@" > "$OUT/$name.yaml"; then pass "render $name"; else fail "render $name"; fi
}
render kps kps prometheus-community/kube-prometheus-stack --version "$KPS_CHART_VERSION" -n monitoring \
  -f "$REPO_ROOT/helm/values/kps.yaml" -f "$OUT/kps-scrape.yaml" \
  --set prometheus.prometheusSpec.externalUrl=https://prometheus.example.com \
  --set alertmanager.alertmanagerSpec.externalUrl=https://alertmanager.example.com \
  --set 'grafana.grafana\.ini.server.root_url=https://grafana.example.com'
render blackbox blackbox prometheus-community/prometheus-blackbox-exporter --version "$BLACKBOX_CHART_VERSION" \
  -n monitoring -f "$REPO_ROOT/helm/values/blackbox.yaml"
render monitoring-extras monitoring-extras "$REPO_ROOT/helm/charts/monitoring-extras" -n monitoring \
  -f "$EX/common.yaml.example" -f "$EX/tgb.yaml.example"
render expense expense "$REPO_ROOT/helm/charts/expense" -n expense \
  -f "$EX/common.yaml.example" -f "$EX/tgb.yaml.example" -f "$EX/images.yaml.example"

log "Extract PrometheusRule spec and Alertmanager config"
python3 - "$OUT" "$RULES_OUT" <<'EOF' && pass "extracted" || fail "extract"
import base64, sys, yaml
out, rules_out = sys.argv[1], sys.argv[2]
for d in yaml.safe_load_all(open(f"{out}/expense.yaml", encoding="utf-8")):
    if d and d["kind"] == "PrometheusRule":
        with open(f"{rules_out}/expense-rules.yaml", "w", encoding="utf-8") as f:
            yaml.safe_dump(d["spec"], f, sort_keys=False, width=1000)
for d in yaml.safe_load_all(open(f"{out}/kps.yaml", encoding="utf-8")):
    if d and d["kind"] == "Secret" and d["metadata"]["name"] == "alertmanager-kps-alertmanager":
        data = d.get("stringData") or {k: base64.b64decode(v).decode() for k, v in d["data"].items()}
        with open(f"{out}/alertmanager.yaml", "w", encoding="utf-8") as f:
            f.write(data["alertmanager.yaml"])
EOF

log "promtool"
if command -v promtool >/dev/null; then
  promtool check rules "$RULES_OUT/expense-rules.yaml" && pass "promtool check rules" || fail "promtool check rules"
  (cd "$REPO_ROOT/tests/rules" && promtool test rules expense-rules.test.yaml) && pass "promtool test rules" || fail "promtool test rules"
else
  skip "promtool not installed (https://github.com/prometheus/prometheus/releases)"
fi

log "amtool"
if command -v amtool >/dev/null; then
  amtool check-config "$OUT/alertmanager.yaml" && pass "amtool check-config" || fail "amtool check-config"
else
  skip "amtool not installed (https://github.com/prometheus/alertmanager/releases)"
fi

log "kubeconform"
if command -v kubeconform >/dev/null; then
  CATALOG='https://raw.githubusercontent.com/datreeio/CRDs-catalog/main/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json'
  # kps renders CRDs themselves; validate everything else strictly.
  for f in kps blackbox monitoring-extras expense; do
    if kubeconform -strict -summary -ignore-missing-schemas=false -skip CustomResourceDefinition \
        -schema-location default -schema-location "$CATALOG" "$OUT/$f.yaml"; then
      pass "kubeconform $f"
    else
      fail "kubeconform $f"
    fi
  done
else
  skip "kubeconform not installed (https://github.com/yannh/kubeconform/releases)"
fi

log "Dashboards"
for f in "$REPO_ROOT"/helm/charts/monitoring-extras/dashboards/*.json; do
  python3 -m json.tool "$f" >/dev/null && pass "json $(basename "$f")" || fail "json $(basename "$f")"
done
python3 - "$REPO_ROOT/helm/charts/monitoring-extras/dashboards" <<'EOF' && pass "datasource uid prometheus everywhere" || fail "datasource uid"
import glob, json, sys
bad = []
for f in glob.glob(sys.argv[1] + "/*.json"):
    d = json.load(open(f, encoding="utf-8"))
    for p in d["panels"]:
        if p.get("datasource", {}).get("uid") != "prometheus":
            bad.append(f"{f}: panel {p['title']}")
        for t in p.get("targets", []):
            if t.get("datasource", {}).get("uid") != "prometheus":
                bad.append(f"{f}: target in {p['title']}")
print("\n".join(bad))
sys.exit(1 if bad else 0)
EOF

log "Scripts"
for f in "$REPO_ROOT"/scripts/*.sh "$REPO_ROOT"/drills/*/*.sh; do
  bash -n "$f" && pass "bash -n ${f#"$REPO_ROOT"/}" || fail "bash -n ${f#"$REPO_ROOT"/}"
done

log "No secrets or ARNs committed"
if git -C "$REPO_ROOT" rev-parse --git-dir >/dev/null 2>&1; then
  if git -C "$REPO_ROOT" grep -n 'hooks.slack.com\|arn:aws' -- ':!*.example' ':!terraform/*'; then
    fail "found webhook URLs or ARNs above"
  else
    pass "git grep"
  fi
else
  skip "not a git repository yet"
fi

[ "$FAIL" = "0" ] && log "All checks passed (see SKIPPED lines)" || { log "Some checks FAILED"; exit 1; }
