#!/usr/bin/env bash
# Copy the files git would commit (tracked + untracked, minus .gitignore'd),
# as they are on disk now, into DIR. Uses a throwaway git index, so it works
# with busybox tar (GitLab alpine) and leaves the real index alone.
# Usage: scripts/lib/copy-commit-files.sh DIR
set -euo pipefail
dest="${1:?usage: copy-commit-files.sh DIR}"
idx="$(mktemp)"
trap 'rm -f "$idx"' EXIT
cp "$(git rev-parse --git-path index)" "$idx" 2>/dev/null || true
GIT_INDEX_FILE="$idx" git add -A
mkdir -p "$dest"
git archive "$(GIT_INDEX_FILE="$idx" git write-tree)" | tar -xf - -C "$dest"
