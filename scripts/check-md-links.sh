#!/usr/bin/env bash
# Checks that every relative link in tracked Markdown files points to a tracked
# file or directory of this repository. Covers [text](target), <a href="target">
# and reference definitions ([id]: target). Code fences and inline code are
# ignored. External links (scheme:), //host and pure anchors (#...) are skipped.
# Exit 0: nothing broken. Exit 1: broken links, listed as
# "BROKEN <file>:<line> -> <target>". Exit 2: nothing could be measured.
set -euo pipefail
cd "$(dirname "$0")"
cd "$(git rev-parse --show-toplevel)"
exec python3 -I - <<'PY'
import posixpath, re, subprocess, sys
from urllib.parse import unquote

def ls(*args):
    out = subprocess.run(["git", "ls-files", "-z", *args], check=True, capture_output=True).stdout
    return [p for p in out.decode("utf-8").split("\0") if p]

tracked = set(ls())
known = set(tracked) | {"."}
for path in tracked:
    while (path := posixpath.dirname(path)):
        known.add(path)

docs = ls("*.md")
if not docs:
    print("NOT MEASURED: no tracked .md files found", file=sys.stderr)
    sys.exit(2)

# The target is either <...> or a run without spaces that may hold one level of ().
TARGET = r"(<[^<>\n]*>|(?:[^\s()]|\([^\s()]*\))+)"
PATTERNS = [
    re.compile(r"\]\(\s*" + TARGET),
    re.compile(r"^ {0,3}\[(?!\^)[^\]]+\]:\s*(<[^<>\n]*>|\S+)"),
    re.compile(r"<a\s[^>]*?href\s*=\s*[\"']([^\"']*)[\"']", re.I),
]
FENCE = re.compile(r"^\s*(?:>\s*)*(?:[-*+]\s+|\d+[.)]\s+)?(`{3,}|~{3,})(.*)$")
CODE = re.compile(r"(?<!`)(`+)(?!`).+?(?<!`)\1(?!`)")

checked = broken = 0
for doc in docs:
    fence = None
    with open(doc, encoding="utf-8") as handle:
        lines = handle.read().split("\n")
    for number, line in enumerate(lines, 1):
        mark = FENCE.match(line)
        if fence:
            if mark and mark[1][0] == fence[0] and len(mark[1]) >= len(fence) and not mark[2].strip():
                fence = None
            continue
        if mark and not (mark[1][0] == "`" and "`" in mark[2]):
            fence = mark[1]
            continue
        text = CODE.sub("", line)
        for raw in (m for pattern in PATTERNS for m in pattern.findall(text)):
            target = raw[1:-1] if raw.startswith("<") else raw
            if re.match(r"[A-Za-z][A-Za-z0-9+.-]*:|//", target):
                continue
            path = unquote(re.split(r"[?#]", target, maxsplit=1)[0])
            if not path:
                continue
            checked += 1
            base = "" if path.startswith("/") else posixpath.dirname(doc)
            resolved = posixpath.normpath(posixpath.join(base, path.lstrip("/")) or ".")
            if resolved not in known:
                broken += 1
                print(f"BROKEN {doc}:{number} -> {target}")
    if fence:
        print(f"NOT MEASURED: {doc} has an unclosed code fence, links after it were skipped", file=sys.stderr)
        sys.exit(2)
print(f"files={len(docs)} relative_links={checked} broken={broken}")
if checked == 0:
    print("no relative links in the documents, so none were checked")
sys.exit(1 if broken else 0)
PY
