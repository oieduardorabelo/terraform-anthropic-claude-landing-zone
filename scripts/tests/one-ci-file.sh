#!/usr/bin/env bash
# A customer repo keeps one of the two CI files (README, "Layout").
# check.sh must pass with either one alone. Runs check.sh in a temp copy of
# the working tree, once without each CI file. Not called by check.sh itself.
set -euo pipefail
cd "$(dirname "$0")/../.."
if [ ! -f .github/workflows/claude-org.yml ] || [ ! -f .gitlab-ci.yml ]; then
  echo "one CI file only: check.sh already runs in that shape"
  exit 0
fi

for drop in .github/workflows/claude-org.yml .gitlab-ci.yml; do
  tmp="$(mktemp -d)"
  git ls-files -co --exclude-standard -z | while IFS= read -r -d '' f; do
    [ -e "$f" ] && printf '%s\0' "$f"
  done | tar --null -T - -cf - | tar -xf - -C "$tmp"
  rm -f "$tmp/$drop"
  (
    cd "$tmp"
    git init -q
    git add -A
    git -c user.name=check -c user.email=check@localhost -c commit.gpgsign=false commit -qm copy
    echo "== check.sh without $drop"
    ./scripts/check.sh >"$tmp.log" 2>&1 || { tail -20 "$tmp.log"; echo "FAIL: check.sh breaks without $drop" >&2; exit 1; }
    tail -1 "$tmp.log"
  )
  rm -rf "$tmp" "$tmp.log"
done
