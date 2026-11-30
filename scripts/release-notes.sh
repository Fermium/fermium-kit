#!/bin/bash
set -euo pipefail
version="${1:?usage: release-notes.sh <version>}"
ref="${REF_NAME:-HEAD}"
limit=1500

clean() {
  local s
  s="$(printf '%s' "$1" | tr -d '\r' \
    | sed -E 's/^[[:space:]]*#+[[:space:]]*//; s/^([[:space:]]*)[*+•][[:space:]]+/\1- /')"
  s="$(printf '%s' "$s" | sed -e :a -e '/^[[:space:]]*$/{$d;N;ba' -e '}' | sed -e '/./,$!d')"
  s="${s#"${s%%[![:space:]]*}"}"
  s="${s%"${s##*[![:space:]]}"}"
  printf '%s' "${s:0:limit}"
}

usable() {
  local t="$1"
  [[ -n "${t//[[:space:]]/}" ]] || return 1
  [[ "$t" =~ ^[[:space:]]*https?://[^[:space:]]*[[:space:]]*$ ]] && return 1
  return 0
}

section() {
  awk -v want="$version" '
    /^##[[:space:]]/ && !/^###/ {
      h = $0
      sub(/^##[[:space:]]+/, "", h)
      sub(/[[:space:]].*$/, "", h)
      gsub(/[\[\]]/, "", h)
      sub(/^v/, "", h)
      if (on) exit
      if (h == want) { on = 1; next }
    }
    on { print }
  ' "$1"
}

emit() {
  local c
  c="$(clean "$1")"
  if usable "$c"; then
    printf '%s\n' "$c"
    exit 0
  fi
}

input="${INPUT_NOTES:-}"
if [[ -n "${input//[[:space:]]/}" && ! "$input" =~ ^[[:space:]]*http ]]; then
  emit "$input"
fi

if [[ -f RELEASE_NOTES.md ]]; then
  sec="$(section RELEASE_NOTES.md)"
  if usable "$(clean "$sec")"; then
    emit "$sec"
  fi
  emit "$(cat RELEASE_NOTES.md)"
fi

emit "$(git tag -l --format='%(contents)' "$ref" 2>/dev/null || true)"
emit "$(git log -1 --format=%s "$ref" 2>/dev/null || true)"
echo "no usable release notes found" >&2
exit 1
