#!/usr/bin/env bash
# Checks that every relative Markdown link in tracked .md files points to a file
# or directory that exists in the repository. External links (scheme://),
# pure anchors (#...), mailto: and tel: are skipped. Exits 1 and lists each
# broken link as "BROKEN <file> -> <target>".
set -euo pipefail
cd "$(dirname "$0")"
cd "$(git rev-parse --show-toplevel)"
files=$(git ls-files '*.md' | wc -l)
if [ "$files" -eq 0 ]; then
  echo "NOT MEASURED: no tracked .md files found" >&2
  exit 2
fi
broken=0
checked=0
while IFS= read -r -d '' file; do
  dir=$(dirname "$file")
  while IFS= read -r target; do
    target=${target%%#*}
    target=${target%% *}
    [ -z "$target" ] && continue
    case "$target" in
      *://*|mailto:*|tel:*) continue ;;
    esac
    checked=$((checked + 1))
    decoded=$(printf '%b' "${target//%/\\x}")
    if [ "${decoded#/}" != "$decoded" ]; then
      path=".${decoded}"
    else
      path="$dir/$decoded"
    fi
    if [ ! -e "$path" ]; then
      echo "BROKEN $file -> $target"
      broken=$((broken + 1))
    fi
  done < <(grep -oE '\]\([^)]+\)' "$file" | sed -E 's/^\]\(//; s/\)$//' || true)
done < <(git ls-files -z '*.md')
echo "checked=$checked broken=$broken"
[ "$broken" -eq 0 ]
