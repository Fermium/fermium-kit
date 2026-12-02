#!/bin/bash
set -euo pipefail
: "${TOKEN:?}" "${SLUG:?}" "${VERSION:?}" "${BUILD:?}"
ED_SIGNATURE="${ED_SIGNATURE:-}"
RELEASE_NOTES="${RELEASE_NOTES:-}"
DIST="${DIST:-dist}"
if [[ "$RELEASE_NOTES" =~ ^[[:space:]]*https?:// ]]; then
  echo "release notes must be Markdown text, not a URL" >&2
  exit 1
fi
API="https://fermium.ltd.uk/api/apps/$SLUG/releases/$VERSION"
file="$(ls "$DIST"/*.dmg 2>/dev/null | head -1 || true)"
[[ -n "$file" ]] || file="$(ls "$DIST"/*.zip | head -1)"
name="$(basename "$file")"
curl -fsS --retry 3 -X PUT "$API/$name" \
  -H "Authorization: Bearer $TOKEN" \
  -H "x-sha256: $(shasum -a 256 "$file" | cut -d' ' -f1)" \
  -H 'content-type: application/octet-stream' \
  --data-binary @"$file"
body="$(jq -nc --arg file "$name" --arg build "$BUILD" --arg sig "$ED_SIGNATURE" --arg notes "$RELEASE_NOTES" \
  '{file: $file}
   + (if $sig != "" then {build: $build, edSignature: $sig} else {} end)
   + (if $notes != "" then {releaseNotes: $notes} else {} end)')"
curl -fsS --retry 3 -X POST "$API/publish" \
  -H "Authorization: Bearer $TOKEN" \
  -H 'content-type: application/json' \
  -d "$body"
