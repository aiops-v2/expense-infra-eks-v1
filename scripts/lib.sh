# Shared helpers, sourced by the other scripts. Not executable on its own.
# shellcheck shell=bash

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TF_DIR="$REPO_ROOT/terraform"
GEN_DIR="$REPO_ROOT/helm/generated"

# shellcheck source=versions.env
source "$REPO_ROOT/scripts/versions.env"

log() { printf '\n==> %s\n' "$*"; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

need() {
  local missing=()
  for cmd in "$@"; do
    command -v "$cmd" >/dev/null 2>&1 || missing+=("$cmd")
  done
  [ "${#missing[@]}" -eq 0 ] || die "missing tools: ${missing[*]}"
}

# terraform output as JSON (cached for one script run).
tf_json() {
  if [ -z "${_TF_JSON:-}" ]; then
    _TF_JSON="$(terraform -chdir="$TF_DIR" output -json)" || die "terraform output failed: run Part 1 (terraform apply) first"
    [ "$_TF_JSON" != "{}" ] || die "terraform output is empty: run Part 1 (terraform apply) first"
  fi
  printf '%s' "$_TF_JSON"
}

# tf_out <jq filter>, e.g. tf_out '.cluster_name.value'
tf_out() {
  tf_json | jq -er "$1" || die "terraform output has no value for $1"
}
