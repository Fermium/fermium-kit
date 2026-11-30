#!/bin/bash
set -euo pipefail
TAP="${1:?usage: bump-cask.sh <tap-dir> <app-dir> <slug> <version> <sha256> [formula-name formula-url formula-sha]}"
APPDIR="$(cd "${2:?}" && pwd)"
SLUG="${3:?}"
VERSION="${4:?}"
SHA="${5:?}"
FORMULA="${6:-}"
FORMULA_URL="${7:-}"
FORMULA_SHA="${8:-}"
cd "$TAP"
cask="Casks/$SLUG.rb"
mkdir -p Casks
cp "$APPDIR/packaging/homebrew/$SLUG.rb" "$cask"
git add "$cask"
sed -E -i.bak "s/^  version \".*\"/  version \"${VERSION}\"/" "$cask"
sed -E -i.bak "s/^  sha256 \".*\"/  sha256 \"${SHA}\"/" "$cask"
rm -f "$cask.bak"
if [[ -n "$FORMULA" ]]; then
  formula="Formula/$FORMULA.rb"
  mkdir -p Formula
  cp "$APPDIR/packaging/homebrew/$FORMULA.rb" "$formula"
  git add "$formula"
  sed -E -i.bak "s|^  url \".*\"|  url \"${FORMULA_URL}\"|" "$formula"
  sed -E -i.bak "s/^  sha256 \".*\"/  sha256 \"${FORMULA_SHA}\"/" "$formula"
  rm -f "$formula.bak"
fi
git diff
git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
git commit -am "$SLUG $VERSION" || { echo "nothing to commit"; exit 0; }
git push
