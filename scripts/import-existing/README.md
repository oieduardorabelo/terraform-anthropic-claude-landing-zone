# import-existing

Bring an existing Claude Platform org under Terraform. Goal: the first `terraform plan` imports what exists and changes none of it.

The first plan is **not** only imports. The root stack also creates new things:

- compliance settings (`module.org_baseline`, `compliance_api = "enabled"`);
- a CI identity (service account, issuer, rule, membership) for each workspace with a `ci:` block in `workspaces.yaml`;
- spend limits per the policy (`modules/policy/policy.json` `spend_scopes`): user limits on `enterprise` if you set them, workspace limits if the plan maps to `workspace`. A new spend limit takes over an existing limit for the same scope and period, and changes its amount. Default for `console` is `none` (no spend limits).

Read the plan. Every `create` and `update` must be one you expect.

## What is here

| Path | What it does |
|---|---|
| `discover/` | Terraform root with no resources. Reads workspaces, users (with org role), service accounts, federation issuers and rules with data sources. Writes one output, `org`. |
| `fetch-memberships.ts` | Adds workspace members and workspace service accounts to `org.json`. Read-only Admin API calls with an `org:admin` access token. |
| `generate.ts` | Reads `org.json`, writes `workspaces.yaml` and `imports.tf`. Reads tier rules from `modules/policy/policy.json` and CI facts from `modules/ci-federation/platforms.json`. |
| `tests/` | Offline tests with a recorded fixture. |

Why `fetch-memberships.ts`? Provider `anthropic` 0.1.0 has **no data source** that lists workspace members or workspace service accounts. The script calls the same API the provider uses:
`GET /v1/organizations/workspaces/{id}/members` and `GET /v1/organizations/workspaces/{id}/service_accounts`.
Upstream [PR #12](https://github.com/anthropics/terraform-provider-anthropic/pull/12) adds `anthropic_workspace_members` and `anthropic_workspace_service_accounts`. After a release with them, `discover/` can read memberships and this script goes away.

All scripts are TypeScript for Bun >= 1.2, with no packages. `tsc` runs in strict mode in `scripts/check.sh`.

## Steps (org admin, signed in with `ant`)

Use an `org:admin` OAuth login, not an Admin API key. The API refuses Admin API keys for service accounts and workspace service accounts ([Credentials for each resource](https://platform.claude.com/docs/en/cli-sdks-libraries/sdks/terraform/behavior#credentials-for-each-resource)).

```sh
unset ANTHROPIC_API_KEY                         # a set key wins over a profile
ant auth login --profile admin --admin

# 1. Read the org (no resources; apply only reads data).
#    The provider uses the `admin` profile (variable `profile`, default "admin").
cd discover
terraform init
terraform apply -auto-approve -var organization_id=<org uuid from `ant auth status`>
terraform output -json org > ../org.json
cd ..

# 2. Add members and service account memberships.
#    The script needs an org:admin access token in ANTHROPIC_AUTH_TOKEN.
export ANTHROPIC_AUTH_TOKEN=$(ant auth print-credentials --profile admin --access-token)
bun fetch-memberships.ts org.json
unset ANTHROPIC_AUTH_TOKEN                      # it would win over profiles later

# 3. Generate files
bun generate.ts org.json --org-plan console --out-dir out/   # or --org-plan enterprise
```

Token command source: [CLI authentication, Admin access](https://platform.claude.com/docs/en/cli-sdks-libraries/cli/authentication#admin-access). The token is short-lived; on 401, run the `export` line again.

`--org-plan` values, tiers and the workspace role list come from `modules/policy/policy.json` (the one source of rules). Use `--policy PATH` for another file. `--default-tier` (default `dev`) is used when a workspace color matches no tier.

4. Read the warnings (stderr). Fix what they say (see below).
5. Copy `out/workspaces.yaml` and `out/imports.tf` into the root stack. Run `terraform plan`. Check it: imports for what exists, plus the creates listed at the top of this page, and no change to imported workspaces you did not expect. Apply, then delete `imports.tf`.

## How it decides

- **Key**: workspace name to lowercase, digits and hyphens (`Data Team` -> `data-team`). Same key twice gets `-2`, `-3`.
- **Tier**: the tier whose `display_color` matches the workspace color (case-insensitive). No match: `--default-tier`.
- **Skipped**:
  - the org default workspace. Every org has one; it cannot be created, archived or renamed, so Terraform does not own it. `discover/` finds it by reading workspaces with and without `include_default`.
  - workspace members whose org role is `admin` or `billing`. They already hold a role in every workspace, and the API rejects adding or removing them ([Organization resources](https://platform.claude.com/docs/en/cli-sdks-libraries/sdks/terraform/behavior#organization-resources)). Their workspace role (even `workspace_billing`) is not checked.
  - implicit service account memberships (`implicit = true`). Every service account has one in the default workspace; it cannot be removed.
  - archived workspaces (not read).

## Pipeline identities

A pipeline identity made by `modules/ci-federation` (issuer + service account + rule) comes back as a `ci:` block, with 4 imports under `module.workspace_ci["<key>"]`. The script matches it only when all of these are true:

- the rule has scope `workspace:developer` and is bound to this one workspace;
- names are `<key>-ci`, `<key>-ci-issuer`, `<key>-ci-rule`;
- claims are repo name, repo ID, owner ID and ref of one platform in `modules/ci-federation/platforms.json`, plus an event condition.

Anything else stays a plain workspace service account, with a `ci_not_matched` warning. The rule and issuer stay out of Terraform.

The first plan shows one update on each imported rule: it sets `workspace_id` to the same workspace. The provider does not read that input back on import. Nothing changes in the org, and the next plan is clean.

## Warnings

| Warning | Meaning | What to do |
|---|---|---|
| `color_change` | Color matches no tier. First plan changes the color. | Accept, or set the right `tier` in the YAML. |
| `tags_change` | The workspace module sets tags to `{tier = <tier>}`. Existing tags differ, so the first plan changes them. | Accept, or change the module. |
| `role_not_allowed` | A member role is not allowed by the tier. **Plan fails validation.** | Change the `tier` or the member role in the YAML. |
| `key_renamed` | Two names gave the same key. | Rename the key in YAML and in `imports.tf` if you want. |
| `skipped_default` | Default workspace left out. | Nothing. |
| `skipped_org_role` | Member is an org admin or billing member; left out. | Nothing. Manage their access through the org role. |
| `ci_not_matched` | A service account is the target of a federation rule that is not a `ci-federation` identity (made by hand, or by an older version). | Nothing, or recreate it with a `ci:` block and archive the old one in the Console. |

Exit code 0 = files written. Exit code 2 = bad input (message says why); nothing written.

## Tests

```sh
bun test                                       # from this folder
cd discover && terraform fmt -check -recursive && terraform init -backend=false -input=false && terraform validate
```

Tests use `tests/fixtures/policy.json`, not the real policy, so they do not break when policy values change. Tests that call `terraform` (fmt check of `imports.tf`, `yamldecode` of the YAML) skip when it is not on PATH.
