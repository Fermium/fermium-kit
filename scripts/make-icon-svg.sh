#!/bin/bash
set -euo pipefail
SVG="${1:-docs/brand/icon.svg}"
OUT="${2:-Resources/AppIcon.icns}"
SMALL="$(dirname "$SVG")/icon-small.svg"
SET="$(mktemp -d)/icon.iconset"
mkdir -p "$SET"
render() {
    if [ "$1" -lt 64 ]; then rsvg-convert -w "$1" -h "$1" "$SMALL" -o "$2"; else rsvg-convert -w "$1" -h "$1" "$SVG" -o "$2"; fi
}
for s in 16 32 128 256 512; do
    render $s "$SET/icon_${s}x${s}.png"
    render $((s * 2)) "$SET/icon_${s}x${s}@2x.png"
done
iconutil -c icns "$SET" -o "$OUT"
echo "$OUT"
