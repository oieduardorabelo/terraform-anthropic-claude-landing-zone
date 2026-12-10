# Single source of truth for org rules. No resources here.
# The tables live in policy.json so other modules (workspace, org-baseline)
# and scripts (scripts/import-existing) read the same rules as Terraform.
# Edit policy.json, not this file.

locals {
  policy = jsondecode(file("${path.module}/policy.json"))

  # All workspace_role values the provider accepts (anthropic 0.1.0 schema).
  workspace_roles = local.policy.workspace_roles

  # Valid spend_scope values: user, workspace, none.
  spend_scope_values = local.policy.spend_scope_values

  # Tier => rules for workspaces of that tier.
  tiers = local.policy.tiers

  # Org plan => spend limit scope this org uses.
  spend_scopes = local.policy.spend_scopes
}
