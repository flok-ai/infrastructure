#!/usr/bin/env bash
# Deletes orphaned manifests from Azure Container Registry, calculated at run time.
#
# Why this exists: `acr purge --untagged` lists the untagged children of OCI indexes as orphans,
# even when a tagged index (a release, `latest`) still references them. Deleting those would break
# the image while its tag survives. This script keeps everything a remaining tag can reach.
#
# A manifest is deleted only when ALL of these hold:
#   - it has no tags,
#   - no tagged manifest in the repository is, or references as an index child, its digest,
#   - it is older than MIN_AGE_HOURS (a build pushes children before it tags the index),
#   - it is not locked (write or delete disabled).
#
# Usage: ACR_NAME=<registry> scripts/sweep-acr.sh [--dry-run]
# Needs az (logged in), docker with buildx, and jq. Run `az acr login` first; this script does.
set -euo pipefail

registry="${ACR_NAME:?set ACR_NAME}"
min_age_hours="${MIN_AGE_HOURS:-24}"
dry_run=0
[ "${1:-}" = "--dry-run" ] && dry_run=1

az acr login --name "$registry" >/dev/null

# ISO-8601 UTC strings compare correctly as text. GNU date first, then BSD/macOS date.
cutoff="$(date -u -d "-${min_age_hours} hours" +%Y-%m-%dT%H:%M:%SZ 2>/dev/null ||
  date -u -v-"${min_age_hours}"H +%Y-%m-%dT%H:%M:%SZ)"
login_server="$registry.azurecr.io"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

total_candidates=0

for repo in $(az acr repository list --name "$registry" --output tsv); do
  tags="$(az acr repository show-tags --name "$registry" --repository "$repo" --output tsv)"
  if [ -z "$tags" ]; then
    echo "skip $repo: no tags, refusing to treat every manifest as an orphan"
    continue
  fi

  # Protected set: each tagged manifest and, for an index, every child it references.
  # Any failure here aborts the script (set -e), so an unreadable index can never shrink the set.
  protected="$work/protected"
  : >"$protected"
  tag_count=0
  for tag in $tags; do
    tag_count=$((tag_count + 1))
    az acr repository show --name "$registry" --image "$repo:$tag" --query digest --output tsv >>"$protected"
    manifest="$(docker buildx imagetools inspect "$login_server/$repo:$tag" --raw)"
    printf '%s' "$manifest" | jq -r '.manifests[]?.digest' >>"$protected"
  done
  sort -u -o "$protected" "$protected"

  # Untagged, old, unlocked manifests that are not protected.
  candidates="$work/candidates"
  az acr manifest list-metadata --registry "$registry" --name "$repo" --output json |
    jq -r --arg cutoff "$cutoff" '
      .[]
      | select((.tags // []) | length == 0)
      | select(.lastUpdateTime < $cutoff)
      | select(.changeableAttributes.deleteEnabled != false and .changeableAttributes.writeEnabled != false)
      | .digest' |
    sort -u |
    grep -vxFf "$protected" >"$candidates" || true

  count="$(grep -c . "$candidates" || true)"
  total_candidates=$((total_candidates + count))
  echo "$repo: $tag_count tag(s), $(grep -c . "$protected" || true) protected digest(s), $count orphan(s) older than ${min_age_hours}h"

  while read -r digest; do
    [ -n "$digest" ] || continue
    if [ "$dry_run" = 1 ]; then
      echo "  would delete $repo@$digest"
    else
      echo "  deleting $repo@$digest"
      az acr repository delete --name "$registry" --image "$repo@$digest" --yes
    fi
  done <"$candidates"
done

if [ "$dry_run" = 1 ]; then
  echo "dry run: $total_candidates manifest(s) would be deleted"
else
  echo "deleted $total_candidates manifest(s)"
fi
