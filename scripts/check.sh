#!/usr/bin/env bash
# The full offline gate. Same command locally and in both CI pipelines.
# Needs: terraform, terramate, python3, git. No Anthropic credentials.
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

echo "== values shared by CI and Terramate are equal"
python3 scripts/check_consistency.py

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

echo "== import script tests"
python3 -m unittest discover -s scripts/import-existing/tests 2>&1 | tail -1

echo "== all checks passed"
