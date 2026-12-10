output "tiers" {
  description = "Map of tier name to rules: display_color, allowed_workspace_roles, workspace_spend_cents."
  value       = local.tiers
}

output "spend_scope" {
  description = "Spend limit scope for this org plan: user, workspace or none. Defaults in policy.json: enterprise = user, console = none."
  value       = local.spend_scopes[var.org_plan]

  precondition {
    condition     = alltrue([for scope in values(local.spend_scopes) : contains(local.spend_scope_values, scope)])
    error_message = "policy.json spend_scopes has a value that is not in spend_scope_values (user, workspace, none)."
  }

  precondition {
    condition     = alltrue([for tier in values(local.tiers) : length(setsubtract(tier.allowed_workspace_roles, local.workspace_roles)) == 0])
    error_message = "policy.json tiers.<tier>.allowed_workspace_roles has a value that is not in workspace_roles."
  }
}
