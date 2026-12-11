# policy

Single source of truth for org rules. No resources. The rules live in `policy.json`; other modules (`workspace`, `org-baseline`) and `scripts/import-existing` read the same file.

## Inputs

| Name | Type | Notes |
|------|------|-------|
| `org_plan` | string | A key of `spend_scopes` in `policy.json` (`enterprise`, `console`). Validated. |

## Outputs

| Name | What |
|------|------|
| `tiers` | Map of tier (`sandbox`, `dev`, `prod`) to `{ display_color, allowed_workspace_roles, workspace_spend_cents }`. |
| `spend_scope` | Spend limit scope for the plan: `user`, `workspace` or `none`. |

## policy.json

| Key | What |
|-----|------|
| `workspace_roles` | Every provider `workspace_role`. The one list of roles; modules and scripts read it. |
| `spend_scope_values` | Valid spend scopes: `user`, `workspace`, `none`. `workspace` stays valid even when no plan maps to it. |
| `tiers` | Rules per tier. |
| `spend_scopes` | Org plan => spend scope. Every value must be in `spend_scope_values` (checked). |

Default spend scopes:

- `enterprise` => `user` (limits per user, set in `org-baseline`).
- `console` => `none` (no spend limits). Workspace spend limits through the API are early access on Claude Platform orgs (`console`). Set `console` to `workspace` only after Anthropic enables workspace limits through the API for your org.

Tier rules (placeholders, edit `policy.json`):

- `sandbox`, `dev`: `workspace_developer`, `workspace_restricted_developer`, `workspace_user`.
- `prod`: `workspace_restricted_developer`, `workspace_user` only. No human admins. CI service accounts are set per workspace.

Spend amounts are strings in minor units (cents for USD): `"20000"` is $200.00.

## Example

```hcl
module "policy" {
  source   = "./modules/policy"
  org_plan = "console"
}
```
