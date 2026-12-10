#!/usr/bin/env bash
# Write an Anthropic federation profile from a CI OIDC token, so Terraform
# can log in without a stored key. Same script for GitLab CI and GitHub Actions.
#
# Needs (env):
#   ANTHROPIC_OIDC_JWT              the CI OIDC token (GitLab id_token / GitHub OIDC)
#   ANTHROPIC_FEDERATION_RULE_ID    fdrl_...  (the org:admin rule, docs/bootstrap.md)
#   ANTHROPIC_SERVICE_ACCOUNT_ID    svac_...
#   ANTHROPIC_ORGANIZATION_ID       org UUID
# Optional:
#   ANTHROPIC_WORKSPACE_ID          wrkspc_... (only for workspace-scoped rules)
#   ANTHROPIC_CONFIG_DIR            default: $HOME/.config/anthropic
#
# After it runs, use: export ANTHROPIC_PROFILE=ci
# A profile (not plain env vars) is needed: terraform connects twice, and a CI
# token with a jti claim is accepted only once; the profile caches the access token.
set -euo pipefail

for v in ANTHROPIC_OIDC_JWT ANTHROPIC_FEDERATION_RULE_ID ANTHROPIC_SERVICE_ACCOUNT_ID ANTHROPIC_ORGANIZATION_ID; do
  if [ -z "${!v:-}" ]; then
    echo "anthropic-login: $v is not set" >&2
    exit 2
  fi
done

# Login files hold a JWT and (after use) a cached org:admin access token.
# CI sets ANTHROPIC_CONFIG_DIR to a per-job temp dir and deletes it after.
umask 077
config_dir="${ANTHROPIC_CONFIG_DIR:-$HOME/.config/anthropic}"
mkdir -p "$config_dir/configs"

token_file="$config_dir/ci-oidc.jwt"
printf '%s' "$ANTHROPIC_OIDC_JWT" > "$token_file"

jq -n \
  --arg rule "$ANTHROPIC_FEDERATION_RULE_ID" \
  --arg sa "$ANTHROPIC_SERVICE_ACCOUNT_ID" \
  --arg org "$ANTHROPIC_ORGANIZATION_ID" \
  --arg ws "${ANTHROPIC_WORKSPACE_ID:-}" \
  --arg path "$token_file" \
  '{
     version: "1.0",
     authentication: {
       type: "oidc_federation",
       federation_rule_id: $rule,
       service_account_id: $sa,
       identity_token: { source: "file", path: $path }
     },
     organization_id: $org
   } + (if $ws == "" then {} else { workspace_id: $ws } end)' \
  > "$config_dir/configs/ci.json"

echo "anthropic-login: wrote profile 'ci' to $config_dir/configs/ci.json" >&2
