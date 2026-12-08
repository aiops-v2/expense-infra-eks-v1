#!/usr/bin/env bash
# Build the three app images and push them to the Part 1 ECR repositories.
#
#   scripts/build-push.sh <app-repos-dir> <tag>
#   scripts/build-push.sh ~/src session-01
#
# <app-repos-dir> holds checkouts of expense-frontend-v1, expense-backend-v1 and
# expense-mysql-v1. Check out the tag you deploy first (git checkout session-01).
# The Dockerfiles live in this repo (docker/<component>/Dockerfile), so the app
# repos need no changes.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

[ "$#" -eq 2 ] || die "usage: $0 <app-repos-dir> <tag>"
APPS_DIR="$(cd "$1" && pwd)" || die "no such directory: $1"
TAG="$2"
[[ "$TAG" =~ ^[A-Za-z0-9_][A-Za-z0-9._-]{0,127}$ ]] || die "invalid image tag: $TAG"

need aws docker git jq terraform

REGION="$(tf_out '.region.value')"
repo_url() { tf_out ".ecr_repository_urls.value.$1"; } # no associative arrays: macOS ships bash 3.2
REGISTRY="$(repo_url backend)"
REGISTRY="${REGISTRY%%/*}"

for c in frontend backend mysql; do
  dir="$APPS_DIR/expense-$c-v1"
  [ -d "$dir" ] || die "missing app repo: $dir"
  if git -C "$dir" rev-parse --git-dir >/dev/null 2>&1; then
    at="$(git -C "$dir" describe --tags --exact-match 2>/dev/null || echo "untagged $(git -C "$dir" rev-parse --short HEAD)")"
    [ "$at" = "$TAG" ] || echo "warning: $dir is at '$at', not at tag '$TAG'"
  fi
done

log "Logging in to $REGISTRY"
aws ecr get-login-password --region "$REGION" | docker login --username AWS --password-stdin "$REGISTRY"

for c in frontend backend mysql; do
  image="$(repo_url "$c"):$TAG"
  log "Building $image"
  # linux/amd64: the nodes are t3 (x86_64), even when you build on an ARM laptop.
  docker build --platform linux/amd64 \
    -f "$REPO_ROOT/docker/$c/Dockerfile" \
    -t "$image" \
    "$APPS_DIR/expense-$c-v1"
  log "Pushing $image"
  docker push "$image"
done

mkdir -p "$GEN_DIR"
printf '%s\n' "$TAG" > "$GEN_DIR/image-tag"
log "Done. Tag $TAG recorded in helm/generated/image-tag (used by generate-values.sh)."
