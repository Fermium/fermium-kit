#!/bin/bash
set -euo pipefail
APP="${1:?usage: sign-app.sh <app> [entitlements]}"
ID="${SIGN_IDENTITY:--}"
ROOT="$(pwd)"
EXE="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$APP/Contents/Info.plist")"
ENT="${2:-$ROOT/Resources/$EXE.entitlements}"
if [[ "$ID" == - ]]; then
  FLAGS=(--force --sign -)
else
  FLAGS=(--force --sign "$ID" --options runtime --timestamp)
  [[ -n "${SIGN_KEYCHAIN:-}" ]] && FLAGS+=(--keychain "$SIGN_KEYCHAIN")
fi
SPARKLE="$APP/Contents/Frameworks/Sparkle.framework"
if [[ -d "$SPARKLE" ]]; then
  B="$SPARKLE/Versions/B"
  codesign "${FLAGS[@]}" "$B/XPCServices/Installer.xpc"
  codesign "${FLAGS[@]}" --preserve-metadata=entitlements "$B/XPCServices/Downloader.xpc"
  codesign "${FLAGS[@]}" "$B/Autoupdate"
  codesign "${FLAGS[@]}" "$B/Updater.app"
fi
for part in "$APP"/Contents/Frameworks/*.framework "$APP"/Contents/Frameworks/*.dylib "$APP"/Contents/Helpers/*; do
  [[ -e "$part" ]] || continue
  codesign "${FLAGS[@]}" "$part"
done
if [[ -f "$ENT" ]]; then
  codesign "${FLAGS[@]}" --entitlements "$ENT" "$APP"
else
  codesign "${FLAGS[@]}" "$APP"
fi
codesign --verify --deep --strict "$APP"
