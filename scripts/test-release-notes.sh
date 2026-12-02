#!/bin/bash
set -euo pipefail
script="$(cd "$(dirname "$0")" && pwd)/release-notes.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
fail=0

check() {
  local name="$1" want="$2" got
  got="$(cd "$work/repo" && bash "$script" 1.2.3 2>/dev/null || true)"
  if [[ "$got" == "$want" ]]; then
    echo "ok $name"
  else
    echo "FAIL $name: wanted [$want] got [$got]"
    fail=1
  fi
}

fresh() {
  rm -rf "$work/repo"
  mkdir "$work/repo"
  git -C "$work/repo" init -q
  git -C "$work/repo" config user.email t@example.com
  git -C "$work/repo" config user.name t
  git -C "$work/repo" config commit.gpgsign false
  git -C "$work/repo" config tag.gpgsign false
  git -C "$work/repo" commit -q --allow-empty -m "Fix the thing"
  unset INPUT_NOTES REF_NAME
}

fresh
check commit-subject "Fix the thing"

git -C "$work/repo" tag -a v1.2.3 -m "Tag headline

- Faster start
- Fewer crashes"
export REF_NAME=v1.2.3
check tag-message "Tag headline

- Faster start
- Fewer crashes"

printf '# Notes\n\n* Whole file item\n' > "$work/repo/RELEASE_NOTES.md"
check whole-file "# Notes

* Whole file item"

printf '## 1.2.4\n- Newer\n\n## v1.2.3\n- Right one\n\n## 1.2.2\n- Older\n' > "$work/repo/RELEASE_NOTES.md"
check version-section "- Right one"

export INPUT_NOTES="From the input"
check input "From the input"

export INPUT_NOTES="https://example.com/notes"
check url-input-rejected "- Right one"

rm "$work/repo/RELEASE_NOTES.md"
check url-input-falls-to-tag "Tag headline

- Faster start
- Fewer crashes"

fresh
git -C "$work/repo" tag -a v1.2.3 -m "https://example.com/changes"
export REF_NAME=v1.2.3
check url-tag-falls-to-commit "Fix the thing"

printf 'https://example.com/x\n' > "$work/repo/RELEASE_NOTES.md"
check url-file-falls-through "Fix the thing"

long="$(printf 'a%.0s' $(seq 1 21000))"
printf '%s\n' "$long" > "$work/repo/RELEASE_NOTES.md"
got="$(cd "$work/repo" && bash "$script" 1.2.3)"
if [[ ${#got} -eq 20000 ]]; then echo "ok limit"; else echo "FAIL limit ${#got}"; fail=1; fi

exit "$fail"
