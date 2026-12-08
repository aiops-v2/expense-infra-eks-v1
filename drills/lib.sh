# Shared helpers for the drills. Sourced, not run.
# shellcheck shell=bash
DRILLS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$DRILLS_DIR/.." && pwd)"
GEN_DIR="$REPO_ROOT/helm/generated"

say() { printf '\n==> %s\n' "$*"; }

# Undo kubectl-made drift: Helm 3's three-way merge puts the live objects back
# to what the chart renders (same values as the last release).
helm_restore_expense() {
  say "helm upgrade expense --reuse-values (reverts the live change)"
  helm upgrade expense "$REPO_ROOT/helm/charts/expense" -n expense --reuse-values --wait --timeout 10m
}
