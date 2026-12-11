variable "org_plan" {
  description = "Claude Platform organization plan. One of the keys of spend_scopes in policy.json (enterprise, console)."
  type        = string

  validation {
    condition     = contains(keys(local.spend_scopes), var.org_plan)
    error_message = "org_plan must be one of the plans in policy.json: enterprise, console."
  }
}
