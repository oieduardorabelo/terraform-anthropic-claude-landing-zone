locals {
  # Same rules file as the policy module (one source for roles, tiers, scopes).
  policy = jsondecode(file("${path.module}/../policy/policy.json"))
}

resource "anthropic_workspace" "this" {
  name          = var.name
  display_color = var.tier_policy.display_color
  tags          = merge(var.tags, { tier = var.tier_name })
}

resource "anthropic_workspace_member" "this" {
  for_each = var.members

  workspace_id   = anthropic_workspace.this.id
  user_id        = each.key
  workspace_role = each.value
}

resource "anthropic_workspace_service_account" "this" {
  for_each = var.service_accounts

  workspace_id       = anthropic_workspace.this.id
  service_account_id = each.key
  workspace_role     = each.value
}

# Only when spend_scope is "workspace". "user" limits live in org-baseline;
# "none" sets no limit. An existing limit for the same scope and period is
# taken over, and its amount changes to the tier amount.
resource "anthropic_beta_spend_limit" "this" {
  count = var.spend_scope == "workspace" ? 1 : 0

  amount = var.tier_policy.workspace_spend_cents
  scope = {
    workspace = {
      workspace_id = anthropic_workspace.this.id
    }
  }
}
