#!/bin/bash
set -euo pipefail
SLUG="${1:?usage: check-build-number.sh <slug> <build>}"
BUILD="${2:?usage: check-build-number.sh <slug> <build>}"
URL="https://fermium.ltd.uk/apps/$SLUG/appcast.xml"
BODY="$(mktemp)"
trap 'rm -f "$BODY"' EXIT
CODE="$(curl -sS --retry 3 -o "$BODY" -w '%{http_code}' "$URL" || echo 000)"
if [[ "$CODE" == 404 || ! -s "$BODY" ]]; then
  echo "no appcast for $SLUG yet, build $BUILD is the first"
  exit 0
fi
if [[ "$CODE" != 200 ]]; then
  echo "could not read $URL (HTTP $CODE)" >&2
  exit 1
fi
HIGHEST="$(sed -n -E 's#.*<sparkle:version>([0-9]+)</sparkle:version>.*#\1#p; s#.*sparkle:version="([0-9]+)".*#\1#p' "$BODY" | sort -n | tail -1)"
if [[ -z "$HIGHEST" ]]; then
  echo "no sparkle:version in the appcast for $SLUG, build $BUILD is accepted"
  exit 0
fi
if (( BUILD <= HIGHEST )); then
  echo "build $BUILD is not greater than the published build $HIGHEST for $SLUG; Sparkle would not offer it" >&2
  exit 1
fi
echo "build $BUILD is greater than the published build $HIGHEST"
