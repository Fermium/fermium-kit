#!/bin/bash
set -euo pipefail
KIT="$(cd "$(dirname "$0")" && pwd)"
VERSION="${1:?usage: package-release.sh <version> [dist]}"
DIST="${2:-dist}"
if [[ -f packaging/release.conf ]]; then
  set -a
  source packaging/release.conf
  set +a
fi
PLIST="${PLIST:-Resources/Info.plist}"
NAME="${NAME:-$(/usr/libexec/PlistBuddy -c 'Print :CFBundleName' "$PLIST")}"
STEM="${STEM:-${NAME// /}}"
ARTIFACT="${ARTIFACT:-dmg}"
BUILD_SCRIPT="${BUILD_SCRIPT:-scripts/build-app.sh}"
export UNIVERSAL="${UNIVERSAL:-0}"
export KIT_SCRIPTS="$KIT"
export VERSION
export BUILD_NUMBER="${BUILD_NUMBER:-${GITHUB_RUN_NUMBER:-1}}"
"$BUILD_SCRIPT" >&2
APP="${APP_PATH:-build/$NAME.app}"
DMG="$DIST/$STEM-$VERSION.dmg"
ZIP="$DIST/$STEM-$VERSION.zip"
mkdir -p "$DIST"
rm -f "$DMG" "$ZIP"
SIGNED=0
[[ "${SIGN_IDENTITY:--}" != - ]] && SIGNED=1
NOTARIZE="${NOTARIZE:-$SIGNED}"

[[ $NOTARIZE == 1 ]] && "$KIT/notarize.sh" "$APP"
if [[ "$ARTIFACT" == dmg ]]; then
  "$KIT/make-dmg.sh" "$APP" "$DMG"
  if [[ $SIGNED == 1 ]]; then
    codesign --force --sign "$SIGN_IDENTITY" --timestamp ${SIGN_KEYCHAIN:+--keychain "$SIGN_KEYCHAIN"} "$DMG"
  fi
  if [[ $NOTARIZE == 1 ]]; then
    "$KIT/notarize.sh" "$DMG"
    "$KIT/verify-signature.sh" "$APP" "$DMG"
  fi
elif [[ $NOTARIZE == 1 ]]; then
  "$KIT/verify-signature.sh" "$APP"
fi
ditto -c -k --keepParent "$APP" "$ZIP"
if [[ "$ARTIFACT" == dmg ]]; then
  (cd "$DIST" && shasum -a 256 -- "$(basename "$DMG")" "$(basename "$ZIP")" > SHA256SUMS.txt && cat SHA256SUMS.txt)
else
  (cd "$DIST" && shasum -a 256 -- "$(basename "$ZIP")" > SHA256SUMS.txt && cat SHA256SUMS.txt)
fi
