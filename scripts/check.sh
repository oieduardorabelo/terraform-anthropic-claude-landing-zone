#!/usr/bin/env bash
# The full offline gate. Same command locally and in both CI pipelines.
# Needs: terraform, terramate, bun, git. No Anthropic credentials.
# TypeScript for the type check comes from `bun x` at the version CI pins.
set -euo pipefail
cd "$(dirname "$0")/.."

echo "== generated code is current"
terramate generate >/dev/null
git diff --exit-code -- '*_terramate_generated_*'
if [ -n "$(git ls-files --others --exclude-standard -- '*_terramate_generated_*')" ]; then
  echo "untracked generated files: commit them" >&2
  exit 1
fi

echo "== stacks are valid (unique ids and names)"
terramate list >/dev/null
dupes="$(grep -h '^  name ' live/*/*/stack.tm.hcl | sort | uniq -d)"
if [ -n "$dupes" ]; then
  echo "duplicate stack names (they would share state): $dupes" >&2
  exit 1
fi

echo "== no secrets in files git would commit"
# Anthropic API/Admin keys and OAuth tokens (sk-ant-<kind><nn>-...), private keys.
# Tracked and untracked files; .gitignore'd files (.anthropic/, state) are skipped.
if git grep -nIE --untracked 'sk-ant-[a-z]+[0-9]{2}-[A-Za-z0-9_-]{20,}|-----BEGIN [A-Z ]*PRIVATE KEY-----' -- . ; then
  echo "secret-like value above: remove it (and rotate it if it was real)" >&2
  exit 1
fi

echo "== values shared by CI and Terramate are equal"
bun scripts/check-consistency.ts

echo "== fmt"
terraform fmt -check -recursive

echo "== module and stack tests"
for d in modules/*/ live/*/*/; do
  echo "-- $d"
  (
    cd "$d"
    terraform init -backend=false -input=false >/dev/null
    terraform validate -no-color >/dev/null
    terraform test -no-color | tail -1
  )
done

echo "== scripts: strict type check"
# One version source: the CI files (check-consistency.ts keeps them equal).
ts_version=""
for f in .github/workflows/claude-org.yml .gitlab-ci.yml; do
  [ -f "$f" ] && ts_version="$(awk -F'"' '/^ *TYPESCRIPT_VERSION:/ {print $2; exit}' "$f")" && [ -n "$ts_version" ] && break
done
[ -n "$ts_version" ] || { echo "TYPESCRIPT_VERSION not found in a CI file" >&2; exit 1; }
bun x --package "typescript@${ts_version}" tsc -p .

echo "== import script tests"
(cd scripts/import-existing && bun test 2>&1 | tail -4)

echo "== all checks passed"
