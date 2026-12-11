# ci-federation

Lets a CI pipeline (GitHub Actions or GitLab CI) get short-lived Anthropic tokens with its own OIDC token (RFC 7523 jwt-bearer). No API key is stored in CI.

Creates:

- `anthropic_federation_issuer.this`: trusts the CI OIDC issuer.
- `anthropic_service_account.this`: the identity the pipeline acts as (`organization_role = "developer"`).
- `anthropic_workspace_service_account.this`: makes the service account a `workspace_developer` in `workspace_id`.
- `anthropic_federation_rule.this`: maps "this repo (by ID), this branch, these events" to the service account, scope `workspace:developer`, enabled in `workspace_id` only.

## Why not org:admin

The pipeline can **not** get `org:admin` from this module. The API blocks it:

- OAuth callers (Terraform signed in with `ant auth login`, or a federated token) can only create or change rules with `oauth_scope` `workspace:developer` or `workspace:inference`. An `org:admin` rule must be made by a human in the Claude Console. Source: [Permissions and constraints](https://platform.claude.com/docs/en/manage-claude/wif-admin-api#permissions-and-constraints), and the `oauth_scope` description in the provider schema.
- The WIF endpoints do not accept Admin API keys.
- A federated token can not set `organization_role = "admin"`.

So this module fixes (enforces, no input):

| Setting | Value | Why |
| --- | --- | --- |
| `oauth_scope` | `workspace:developer` | Only scope Terraform can set that can manage workspace resources. `workspace:inference` is too small for Terraform. |
| `organization_role` | `developer` | The scope caps the token below the role anyway. Admin gives nothing here and widens risk. |
| workspace binding | `workspace_id` (one workspace) | Docs say prefer `workspace_id` over `applies_to_all_workspaces`. Each token is scoped to one workspace anyway. |

What the pipeline can do with this: manage workspace resources (Managed Agents, files, skills) in that workspace, and call Claude.

What it can not do: manage organization resources (workspaces, members, service accounts, federation). For an org-level Terraform pipeline, a human creates one `org:admin` rule once in the Console ([Bootstrap a workload to manage WIF](https://platform.claude.com/docs/en/manage-claude/wif-admin-api#bootstrap-a-workload-to-manage-wif)) on its own issuer. Keep that rule out of Terraform, because Terraform can not update it or its issuer later.

## Match rule

One lookup table in `main.tf` (`local.platforms`) holds the facts per `ci_platform`. The rule matches exact `claims` plus a CEL `condition` for the events. Never a wildcard subject.

| ci_platform | Default issuer | Claims matched | Events allowed (default) |
| --- | --- | --- | --- |
| `github` | `https://token.actions.githubusercontent.com` | `repository`, `repository_id`, `repository_owner_id`, `ref = refs/heads/<branch>` | `event_name` in `push`, `workflow_dispatch`, `schedule` |
| `gitlab` | none, `issuer_url` required (gitlab.com or self-managed host) | `project_path`, `project_id`, `namespace_id`, `ref = <branch>`, `ref_type = branch`, `ref_protected = "true"` | `pipeline_source` in `push`, `web`, `schedule` |

Why IDs: names can be reused. If someone deletes or renames a repo, a new repo can take the old name. IDs never change and are never reused, so only the real repo gets a token.

Why events: some events run with the main branch ref but can run code from a pull request. GitHub `pull_request_target` is one. The default list leaves them out. Set `events` to change the list.

Why claims and not `subject_prefix` for GitHub: GitHub writes `sub` in more than one format (`ref:`, `environment:`, `pull_request`, and an immutable `OWNER@ID/REPO@ID` form for new repos). Anthropic's own Terraform example matches claims for the same reason.

Claim sources: [GitHub OIDC reference](https://docs.github.com/en/actions/reference/security/oidc), [GitLab ID token claims](https://docs.gitlab.com/ci/secrets/id_token_authentication/).

Inputs reject: unknown `ci_platform`, `gitlab` with no `issuer_url`, non-https `issuer_url`, empty or wildcard `repository` / `branch` / `audience`, `repository` without an owner/group, non-numeric `repository_id` / `owner_id`, empty or wildcard `events`, bad `service_account_name`, `workspace_id` not like `wrkspc_...`.

## Inputs

| Name | Type | Default | Notes |
| --- | --- | --- | --- |
| `ci_platform` | string | - | `github` or `gitlab`. |
| `issuer_url` | string | `null` | Required for `gitlab`. Overrides the GitHub default (for GitHub Enterprise Server). |
| `repository` | string | - | `owner/repo` (GitHub) or `group[/subgroup]/project` (GitLab). |
| `repository_id` | string | - | Numeric. GitHub: `gh api repos/OWNER/REPO --jq .id`. GitLab: project ID (Settings > General). |
| `owner_id` | string | - | Numeric. GitHub: `gh api repos/OWNER/REPO --jq .owner.id`. GitLab: namespace (group) ID. |
| `events` | list(string) | `null` | Events that may get a token. `null` = platform default (table above). |
| `branch` | string | `main` | One exact branch. On GitLab it must be protected. |
| `workspace_id` | string | - | `wrkspc_...` the tokens are scoped to. |
| `service_account_name` | string | - | Slug. Issuer is `<name>-issuer`, rule is `<name>-rule`. |
| `audience` | string | `null` | Exact `aud` your pipeline sets. Set it to the same value you put in the pipeline (see below). |

## Outputs

| Name | Notes |
| --- | --- |
| `ci_env` | Map: `ANTHROPIC_FEDERATION_RULE_ID`, `ANTHROPIC_SERVICE_ACCOUNT_ID`, `ANTHROPIC_WORKSPACE_ID`. Not secret. Add `ANTHROPIC_ORGANIZATION_ID` yourself. |

## Example

Apply once at a terminal signed in as an org admin (`ant auth login --profile admin --admin`).

```hcl
module "ci" {
  source = "./modules/ci-federation"

  ci_platform          = "gitlab"
  issuer_url           = "https://gitlab.com"
  repository           = "acme/platform/agents"
  repository_id        = "4242"
  owner_id             = "1717"
  branch               = "main"
  workspace_id         = "wrkspc_01AbCdEf23GhIj"
  service_account_name = "agents-ci"
  audience             = "https://api.anthropic.com"
}

output "ci_env" {
  value = module.ci.ci_env
}
```

## How the pipeline uses it

### 1. Get the OIDC token into a file

GitLab:

```yaml
terraform:
  id_tokens:
    ANTHROPIC_OIDC_TOKEN:
      aud: https://api.anthropic.com   # same as the module `audience`
  rules:
    - if: $CI_COMMIT_REF_PROTECTED == "true" && $CI_COMMIT_BRANCH == "main"
  script:
    - printf '%s' "$ANTHROPIC_OIDC_TOKEN" > /tmp/anthropic-jwt
```

GitHub:

```yaml
permissions:
  id-token: write
  contents: read

steps:
  - name: Fetch OIDC token
    run: |
      curl -sS -H "Authorization: Bearer $ACTIONS_ID_TOKEN_REQUEST_TOKEN" \
        "$ACTIONS_ID_TOKEN_REQUEST_URL&audience=https://api.anthropic.com" \
        | jq -r .value > /tmp/anthropic-jwt
```

### 2. Let the Terraform provider use it (confirmed in docs)

Source: [Run Terraform from a pipeline](https://platform.claude.com/docs/en/cli-sdks-libraries/sdks/terraform/authentication#run-terraform-from-a-pipeline) and [WIF reference](https://platform.claude.com/docs/en/manage-claude/wif-reference#profile-configuration-file).

Use a **federation profile**, not the plain federation env vars. `terraform apply` connects twice (plan, then apply). The API accepts a token with a `jti` claim only once (GitHub and GitLab tokens both carry `jti`), so the second connection needs the access token that a profile caches.

Write `$ANTHROPIC_CONFIG_DIR/configs/ci.json` (default dir `~/.config/anthropic`) from the `ci_env` values:

```json
{
  "version": "1.0",
  "authentication": {
    "type": "oidc_federation",
    "federation_rule_id": "fdrl_...",
    "service_account_id": "svac_...",
    "identity_token": { "source": "file", "path": "/tmp/anthropic-jwt" }
  },
  "organization_id": "00000000-0000-0000-0000-000000000000",
  "workspace_id": "wrkspc_..."
}
```

Then in the job:

```sh
export ANTHROPIC_PROFILE=ci
unset ANTHROPIC_API_KEY ANTHROPIC_AUTH_TOKEN   # these win over a profile
terraform plan && terraform apply -auto-approve
```

Provider block: set `organization_id`, and `workspace_id` to the same workspace (the provider stops if the token is for another one). Or pin the profile with `profile = "ci"`.

Env vars the SDK reads for federation (confirmed): `ANTHROPIC_FEDERATION_RULE_ID`, `ANTHROPIC_ORGANIZATION_ID`, `ANTHROPIC_IDENTITY_TOKEN_FILE` or `ANTHROPIC_IDENTITY_TOKEN`, `ANTHROPIC_SERVICE_ACCOUNT_ID`, `ANTHROPIC_WORKSPACE_ID`, `ANTHROPIC_PROFILE`, `ANTHROPIC_CONFIG_DIR`. Fine for scripts that call Claude once; for Terraform use the profile.

## Renames

Renames are destroy and create of protected resources. The service account, issuer and rule keep the provider default `deletion_protection = true`, so such a plan fails.

- Renaming `service_account_name` replaces the service account (see [Rename a service account](https://platform.claude.com/docs/en/cli-sdks-libraries/sdks/terraform/operations#rename-a-service-account)).
- Renaming the workspace key the root uses (`module.workspace_ci["<key>"]`) changes every resource address. Add `moved` blocks from the old key to the new key, or Terraform plans destroy and create.

The module does not set `create_before_destroy` on the service account: two service accounts that are not archived can not share a name, and protection blocks the replace anyway. To really replace one, first turn protection off: [Destroy or replace a protected resource](https://platform.claude.com/docs/en/cli-sdks-libraries/sdks/terraform/operations#destroy-or-replace-a-protected-resource).

## Open items

- **Default audience.** With `audience = null`, the rule falls back to "Anthropic's expected audience for the issuer". The docs do not say what that value is. Anthropic's GitHub guide uses `https://api.anthropic.com`. Set `audience` to that and use the same `aud` in the pipeline until confirmed.
- **GitLab claim types.** `project_id` and `namespace_id` are strings in GitLab's sample token, like `ref_protected`. Same check as below.
- **GitLab `ref_protected` type.** GitLab's sample token shows `"ref_protected": "false"` (a string), but the claim table reads like a boolean. `claims` matches strings only. Decode a real token once and check. If it is a boolean, the match will fail; switch to a CEL `condition`.
- **Shared issuer check.** Anthropic rejects rules on shared issuers (GitHub Actions, gitlab.com) that do not name your repo. We name the repo, but the exact server check is not documented.
- **GitLab guide.** Anthropic has no GitLab-specific WIF page. GitLab settings here come from GitLab docs and the generic OIDC rules.
