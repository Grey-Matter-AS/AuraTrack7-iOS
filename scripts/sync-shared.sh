#!/bin/sh
# Copies the shared files from the web repository (D-23). Never edit the copies here.
#   scripts/sync-shared.sh <path-to-web-repo>           copy from its latest commit
#   scripts/sync-shared.sh <path-to-web-repo> --check   fail if a copy differs from the recorded commit
set -eu
[ $# -ge 1 ] || { echo "usage: $0 <path-to-web-repo> [--check]" >&2; exit 2; }
src=$1
cd "$(dirname "$0")/.."
paths="AuraTrack7-Shared/packages/i18n AuraTrack7-Shared/packages/ui/src/tokens.css
docs/plan/feature-checklist.md docs/plan/report-inventory.md docs/plan/reports-6.1
docs/decisions/locked-start.md docs/brand/logo-mark.png"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
if [ "${2:-}" = "--check" ]; then
  commit=$(cat SHARED_SOURCE)
else
  commit=$(git -C "$src" rev-parse HEAD)
fi
# shellcheck disable=SC2086
git -C "$src" archive -o "$tmp/shared.tar" "$commit" -- $paths
mkdir "$tmp/files"
tar -xf "$tmp/shared.tar" -C "$tmp/files"
failed=0
for p in $paths; do
  if [ "${2:-}" = "--check" ]; then
    diff -r "$tmp/files/$p" "$p" || failed=1
  else
    rm -rf "$p"
    mkdir -p "$(dirname "$p")"
    cp -R "$tmp/files/$p" "$p"
  fi
done
[ "${2:-}" = "--check" ] || echo "$commit" > SHARED_SOURCE
[ $failed = 0 ] && echo "shared files match $commit"
