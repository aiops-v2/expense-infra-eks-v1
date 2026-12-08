#!/usr/bin/env bash
# Create or update every Secret of Part 2. Idempotent:
#   kubectl create secret ... --dry-run=client -o yaml | kubectl apply -f -
#
# Values come from scripts/secrets.env (see secrets.env.example) or from
# variables already exported in the shell (those win). Nothing is written to
# the repo; values never appear on a command line (temp files, mode 600).
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

need kubectl

ENV_FILE="$REPO_ROOT/scripts/secrets.env"
if [ -f "$ENV_FILE" ]; then
  # Exported values take precedence over the file.
  while IFS='=' read -r key value; do
    [[ "$key" =~ ^[A-Z_][A-Z0-9_]*$ ]] || continue
    value="${value%$'\r'}" # file saved with Windows line endings
    [ -n "${!key:-}" ] || export "$key=$value"
  done < <(grep -E '^[A-Z_][A-Z0-9_]*=' "$ENV_FILE")
fi

for v in MYSQL_ROOT_PASSWORD DB_USER DB_PASSWORD EXPORTER_PASSWORD JWT_SECRET \
         GRAFANA_ADMIN_USER GRAFANA_ADMIN_PASSWORD SLACK_WEBHOOK_URL SMTP_PASSWORD; do
  [ -n "${!v:-}" ] || die "$v is not set (scripts/secrets.env or environment)"
done

safe='^[A-Za-z0-9._@#%+=-]+$'
for v in MYSQL_ROOT_PASSWORD DB_USER DB_PASSWORD EXPORTER_PASSWORD; do
  [[ "${!v}" =~ $safe ]] || die "$v may only contain letters, digits and . _ - @ # % + = (it is embedded in SQL and .my.cnf)"
done
[ "${#JWT_SECRET}" -ge 32 ] || die "JWT_SECRET must be at least 32 characters (openssl rand -hex 32)"
if [ -n "${DEBUG_TOKEN:-}" ] && [ "${#DEBUG_TOKEN}" -lt 8 ]; then
  die "DEBUG_TOKEN must be at least 8 characters"
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
umask 077

# put <file> <value>: write a value without a trailing newline.
put() { printf '%s' "$2" > "$TMP/$1"; }

apply_secret() { # apply_secret <namespace> <name> <key>=<file> ...
  local ns="$1" name="$2"; shift 2
  local args=()
  for kv in "$@"; do args+=("--from-file=${kv%%=*}=$TMP/${kv#*=}"); done
  kubectl -n "$ns" create secret generic "$name" "${args[@]}" --dry-run=client -o yaml | kubectl apply -f -
}

for ns in expense monitoring; do
  kubectl create namespace "$ns" --dry-run=client -o yaml | kubectl apply -f -
done

log "expense/mysql-credentials"
put root "$MYSQL_ROOT_PASSWORD"; put dbuser "$DB_USER"; put dbpass "$DB_PASSWORD"; put exppass "$EXPORTER_PASSWORD"
apply_secret expense mysql-credentials \
  MYSQL_ROOT_PASSWORD=root DB_USER=dbuser DB_PASSWORD=dbpass EXPORTER_PASSWORD=exppass

log "expense/mysql-exporter-cnf"
# host=127.0.0.1, not localhost: forces TCP over loopback (the sidecar has no MySQL socket).
printf '[client]\nuser=exporter\npassword=%s\nhost=127.0.0.1\nport=3306\n' "$EXPORTER_PASSWORD" > "$TMP/mycnf"
apply_secret expense mysql-exporter-cnf .my.cnf=mycnf

log "expense/backend-secrets"
put jwt "$JWT_SECRET"; put debug "${DEBUG_TOKEN:-}"
apply_secret expense backend-secrets JWT_SECRET=jwt DEBUG_TOKEN=debug

log "monitoring/grafana-admin"
put gu "$GRAFANA_ADMIN_USER"; put gp "$GRAFANA_ADMIN_PASSWORD"
apply_secret monitoring grafana-admin admin-user=gu admin-password=gp

log "monitoring/alertmanager-secrets"
put slack "$SLACK_WEBHOOK_URL"; put smtp "$SMTP_PASSWORD"
apply_secret monitoring alertmanager-secrets slack-webhook-url=slack smtp-password=smtp

log "Secrets applied. Changing mysql-credentials later does NOT change existing MySQL users (initdb ran once)."
