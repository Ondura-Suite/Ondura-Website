#!/usr/bin/env bash
# Pulls everything the website shows about the app from Ondura-Core into
# the site folder: screenshots, app icons and the latest release metadata.
#
# Usage: scripts/sync-core.sh <Ondura-Core checkout> [site-dir] [Ondura-Server checkout]
#
# With an Ondura-Server checkout, its screenshots go to assets/screens/server/.
#
# GITHUB_TOKEN is optional; without it the GitHub API rate limit for
# anonymous requests applies (fine for local use).

set -euo pipefail

CORE_DIR="${1:?path to an Ondura-Core checkout required}"
SITE_DIR="${2:-$(dirname "$0")/../site}"
SERVER_DIR="${3:-}"
REPO="${ONDURA_CORE_REPO:-Ondura-Suite/Ondura-Core}"

screens="$SITE_DIR/assets/screens"
brand="$SITE_DIR/assets/brand"
mkdir -p "$screens" "$brand"

# Screenshots: docs/screenshots is the single source of truth.
rm -f "$screens"/*.png
cp "$CORE_DIR"/docs/screenshots/*.png "$screens"/

# Screenshots of the Ondura Server Admin Center and webmail.
if [[ -n "$SERVER_DIR" && -d "$SERVER_DIR/docs/screenshots" ]]; then
  mkdir -p "$screens/server"
  rm -f "$screens/server"/*.png
  cp "$SERVER_DIR"/docs/screenshots/*.png "$screens/server"/
fi

# App icons as shipped with the app, plus their variants for dark backgrounds
# and dark browser tabs, and the logo with the name beside it.
mkdir -p "$brand/dark"
for icon in ondura mail text sheets slides pdf notes planner diagram forms meet sites drive; do
  cp "$CORE_DIR/apps/ondura/public/$icon.svg" "$brand/$icon.svg"
  cp "$CORE_DIR/apps/ondura/public/dark/$icon.svg" "$brand/dark/$icon.svg"
done
cp "$CORE_DIR/apps/ondura/public/symbols/calendar.svg" "$brand/calendar.svg"
cp "$CORE_DIR/apps/ondura/public/symbols/dark/calendar.svg" "$brand/dark/calendar.svg"
cp "$CORE_DIR/apps/ondura/branding/wordmark.svg" "$brand/wordmark.svg"
cp "$CORE_DIR/apps/ondura/branding/wordmark-dark.svg" "$brand/dark/wordmark.svg"

# Latest published release (pre-releases included, drafts excluded),
# reduced to the fields the page needs. Written as release.json so
# visitors never talk to the GitHub API themselves.
auth=()
if [[ -n "${GITHUB_TOKEN:-}" ]]; then
  auth=(-H "Authorization: Bearer $GITHUB_TOKEN")
fi

# write_release <owner/repo> <output file>
write_release() {
  local releases
  if ! releases="$(curl -fsSL --retry 3 "${auth[@]}" \
    -H "Accept: application/vnd.github+json" \
    "https://api.github.com/repos/$1/releases?per_page=20")"; then
    # While deploying, the published site stays as it is rather than telling
    # visitors that there is no version. A local preview does without.
    if [[ -n "${GITHUB_TOKEN:-}" ]]; then
      echo "No answer about the releases of $1" >&2
      return 1
    fi
    releases='[]'
  fi
  echo "$releases" | jq '
    [ .[] | select(.draft | not) ] | first //
    null |
    if . == null then { tag: null } else {
      tag: .tag_name,
      name: .name,
      prerelease: .prerelease,
      published_at: .published_at,
      html_url: .html_url,
      assets: [ .assets[] | { name, size, url: .browser_download_url } ]
    } end
  ' > "$2"
}

write_release "$REPO" "$SITE_DIR/release.json"
write_release "${ONDURA_SERVER_REPO:-Ondura-Suite/Ondura-Server}" "$SITE_DIR/release-server.json"

echo "Synced $(ls "$screens" | wc -l) screenshots, icons, release $(jq -r '.tag // "none"' "$SITE_DIR/release.json") and server release $(jq -r '.tag // "none"' "$SITE_DIR/release-server.json")."
