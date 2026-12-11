# workspace

One Anthropic workspace with its members, service account memberships, and (only when `spend_scope` is `workspace`) a workspace spend limit.

Tier rules come from the `policy` module. This module reads `modules/policy/policy.json` for the role list, tier names and spend scopes; it holds no rules of its own.

## Inputs

| Name | Type | Notes |
|------|------|-------|
| `name` | string | Workspace name. |
| `tier_name` | string | A tier in `policy.json`. Validated. Added as tag `tier`. |
| `tier_policy` | object | One entry of `module.policy.tiers`. Gives `display_color`, allowed roles, spend amount. |
| `spend_scope` | string | `module.policy.spend_scope`: `user`, `workspace` or `none`. Validated. Only `workspace` creates a spend limit. |
| `members` | map(string) | `user_id => workspace_role`. Role must be in `tier_policy.allowed_workspace_roles`. Default `{}`. |
| `tags` | map(string) | Extra tags, for example carried over by the import script. Keys may not start with `anthropic` or be `tier`. Default `{}`. |
| `service_accounts` | map(string) | `service_account_id => workspace_role`. Any role in `policy.json` `workspace_roles`, `workspace_admin` included (for CI). Default `{}`. |

`data_residency` uses the provider default (US). `deletion_protection` stays at the provider default (`true`).

## Outputs

| Name | What |
|------|------|
| `id` | Workspace ID. |

## Resource addresses (used by import scripts)

- `anthropic_workspace.this`
- `anthropic_workspace_member.this["<user_id>"]`
- `anthropic_workspace_service_account.this["<service_account_id>"]`
- `anthropic_beta_spend_limit.this[0]` (only when `spend_scope = "workspace"`)

## Spend limit

Workspace spend limits through the API are early access on Claude Platform orgs (`console`), so the policy default for `console` is `none`. Without access, the API returns 403 "Managing spend limits through the Admin API is not enabled for this organization." When `spend_scope = "workspace"`, the limit takes over an existing limit for the same workspace and period, and changes its amount to the tier amount.

## Example

```hcl
module "workspace" {
  source   = "./modules/workspace"
  for_each = var.workspaces

  name        = each.key
  tier_name   = each.value.tier
  tier_policy = module.policy.tiers[each.value.tier]
  spend_scope = module.policy.spend_scope

  members = {
    "user_01abc" = "workspace_user"
  }
  service_accounts = {
    "svac_01ci" = "workspace_admin"
  }
}
```
