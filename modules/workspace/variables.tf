variable "name" {
  description = "Workspace name."
  type        = string
}

variable "tier_name" {
  description = "Tier name: a key of tiers in modules/policy/policy.json (sandbox, dev, prod). Added to tags as `tier`."
  type        = string

  validation {
    condition     = contains(keys(local.policy.tiers), var.tier_name)
    error_message = "tier_name must be a tier in modules/policy/policy.json."
  }
}

variable "tier_policy" {
  description = "Rules for this tier. Pass one entry of module.policy.tiers."
  type = object({
    display_color           = string
    allowed_workspace_roles = list(string)
    workspace_spend_cents   = string
  })

  validation {
    condition     = length(setsubtract(var.tier_policy.allowed_workspace_roles, local.policy.workspace_roles)) == 0
    error_message = "tier_policy.allowed_workspace_roles has a value that is not a provider workspace_role."
  }
}

variable "spend_scope" {
  description = "Spend limit scope: user, workspace or none (spend_scope_values in policy.json). Pass module.policy.spend_scope. Only \"workspace\" creates a workspace spend limit."
  type        = string

  validation {
    condition     = contains(local.policy.spend_scope_values, var.spend_scope)
    error_message = "spend_scope must be one of spend_scope_values in modules/policy/policy.json: user, workspace, none."
  }
}

variable "members" {
  description = "Map of user_id to workspace_role. Roles must be in tier_policy.allowed_workspace_roles."
  type        = map(string)
  default     = {}

  validation {
    condition     = alltrue([for workspace_role in values(var.members) : contains(var.tier_policy.allowed_workspace_roles, workspace_role)])
    error_message = "Every member workspace_role must be in tier_policy.allowed_workspace_roles for this tier."
  }
}

variable "service_accounts" {
  description = "Map of service_account_id to workspace_role. Any provider workspace_role is allowed."
  type        = map(string)
  default     = {}

  validation {
    condition     = alltrue([for workspace_role in values(var.service_accounts) : contains(local.policy.workspace_roles, workspace_role)])
    error_message = "Every service account workspace_role must be in workspace_roles in modules/policy/policy.json."
  }
}

variable "tags" {
  description = "Extra workspace tags (for example carried over by scripts/import-existing). The module sets `tier` itself."
  type        = map(string)
  default     = {}

  validation {
    condition     = alltrue([for k in keys(var.tags) : !startswith(k, "anthropic") && k != "tier"])
    error_message = "tags keys may not start with `anthropic` and may not be `tier` (the module sets it)."
  }
}
