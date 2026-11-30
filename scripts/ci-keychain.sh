#!/bin/bash
set -euo pipefail
KC="$RUNNER_TEMP/signing.keychain-db"
if [[ "${1:-}" == --cleanup ]]; then
  security delete-keychain "$KC" 2>/dev/null || true
  rm -f "$RUNNER_TEMP/notary-key.p8"
  exit 0
fi
: "${DEVELOPER_ID_P12:?}" "${DEVELOPER_ID_P12_PASSWORD:?}" "${NOTARY_KEY_P8:?}"
KC_PASS="$(openssl rand -hex 24)"
security create-keychain -p "$KC_PASS" "$KC"
security set-keychain-settings -lut 21600 "$KC"
security unlock-keychain -p "$KC_PASS" "$KC"
P12="$RUNNER_TEMP/developer-id.p12"
printf '%s' "$DEVELOPER_ID_P12" | base64 --decode > "$P12"
security import "$P12" -k "$KC" -P "$DEVELOPER_ID_P12_PASSWORD" -f pkcs12 -T /usr/bin/codesign -T /usr/bin/security >/dev/null
rm -f "$P12"
curl -fsSL https://www.apple.com/certificateauthority/DeveloperIDG2CA.cer -o "$RUNNER_TEMP/DeveloperIDG2CA.cer"
security import "$RUNNER_TEMP/DeveloperIDG2CA.cer" -k "$KC" || true
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$KC_PASS" "$KC" >/dev/null
security list-keychains -d user -s "$KC" $(security list-keychains -d user | tr -d '"')
ID="$(security find-identity -v -p codesigning "$KC" | awk '/Developer ID Application/ {print $2; exit}')"
[[ -n "$ID" ]] || { echo "no Developer ID Application identity in DEVELOPER_ID_P12" >&2; exit 1; }
printf '%s' "$NOTARY_KEY_P8" | base64 --decode > "$RUNNER_TEMP/notary-key.p8"
{
  echo "SIGN_IDENTITY=$ID"
  echo "SIGN_KEYCHAIN=$KC"
  echo "NOTARY_KEY_PATH=$RUNNER_TEMP/notary-key.p8"
} >> "$GITHUB_ENV"
echo "signing with $(security find-identity -v -p codesigning "$KC" | awk -F'"' '/Developer ID Application/ {print $2; exit}')"
