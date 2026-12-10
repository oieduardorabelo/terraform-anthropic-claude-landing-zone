variable "compliance_api" {
  description = "Compliance API state for the organization: \"enabled\" or \"disabled\". No default: you must choose."
  type        = string

  validation {
    condition     = contains(["enabled", "disabled"], var.compliance_api)
    error_message = "compliance_api must be \"enabled\" or \"disabled\"."
  }
}

variable "telemetry" {
  description = <<-EOT
    OpenTelemetry (OTLP/HTTP) destination, or null for none.
    - endpoint_url: https URL with a hostname (no IP), port 443 only if given, no query, fragment or user info.
    - workspaces: which workspaces it covers. "all", "include" (only workspace_ids) or "exclude" (all but workspace_ids).
    - workspace_ids: workspace IDs for "include" or "exclude" (at most 100). Must be empty for "all".
    - headers_wo_version: change this number every time telemetry_headers_wo changes.
  EOT
  type = object({
    endpoint_url       = string
    workspaces         = string
    workspace_ids      = optional(set(string), [])
    headers_wo_version = optional(number)
  })
  default = null

  validation {
    condition = var.telemetry == null || (
      length(var.telemetry.endpoint_url) <= 2048 &&
      can(regex("^https://([A-Za-z0-9-]+\\.)+[A-Za-z][A-Za-z0-9-]*(:443)?(/[^?#@]*)?$", var.telemetry.endpoint_url))
    )
    error_message = "telemetry.endpoint_url must be https with a hostname (not an IP), port 443 only if given, no query string, fragment or user info, at most 2048 characters."
  }

  validation {
    condition     = var.telemetry == null || contains(keys(local.telemetry_coverage), try(var.telemetry.workspaces, ""))
    error_message = "telemetry.workspaces must be \"all\", \"include\" or \"exclude\"."
  }

  validation {
    condition     = var.telemetry == null || try(local.telemetry_coverage[var.telemetry.workspaces].needs_workspace_ids == (length(var.telemetry.workspace_ids) > 0), false)
    error_message = "telemetry.workspace_ids must be empty for \"all\" and non-empty for \"include\" or \"exclude\"."
  }

  validation {
    condition     = var.telemetry == null || length(try(var.telemetry.workspace_ids, [])) <= 100
    error_message = "telemetry.workspace_ids can have at most 100 IDs. Use \"all\" or \"exclude\" to cover more."
  }
}

variable "telemetry_headers_wo" {
  description = "Request headers sent with every telemetry delivery, for example { authorization = \"Bearer ...\" }. Write-only: never stored in state. Change telemetry.headers_wo_version when this changes."
  type        = map(string)
  default     = null
  sensitive   = true
  ephemeral   = true

  validation {
    condition     = var.telemetry_headers_wo == null || try(var.telemetry.headers_wo_version, null) != null
    error_message = "Set telemetry.headers_wo_version when telemetry_headers_wo is set."
  }
}

variable "organization_webhook" {
  description = "Organization webhook endpoint, or null for none. Anthropic must turn the feature on for your org first (else the API returns 404)."
  type = object({
    url            = string
    enabled_events = set(string)
    name           = optional(string)
  })
  default = null

  validation {
    condition     = var.organization_webhook == null || startswith(try(var.organization_webhook.url, ""), "https://")
    error_message = "organization_webhook.url must start with https://."
  }

  validation {
    condition     = var.organization_webhook == null || length(try(var.organization_webhook.enabled_events, [])) > 0
    error_message = "organization_webhook.enabled_events must list at least one event type."
  }
}

variable "external_key" {
  description = "Customer managed encryption key (CMEK) on AWS KMS, or null for none. kms_arn is the full key ARN (not an alias)."
  type = object({
    kms_arn      = string
    display_name = optional(string)
  })
  default = null

  validation {
    condition     = var.external_key == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/[A-Za-z0-9-]+$", try(var.external_key.kms_arn, "")))
    error_message = "external_key.kms_arn must be a full AWS KMS key ARN (arn:aws:kms:<region>:<account>:key/<id>). Alias ARNs are not allowed."
  }
}

variable "spend_scope" {
  description = "Which spend limits the organization uses: \"user\", \"workspace\" or \"none\" (spend_scope_values in modules/policy/policy.json). Pass module.policy.spend_scope."
  type        = string

  validation {
    condition     = contains(local.policy.spend_scope_values, var.spend_scope)
    error_message = "spend_scope must be one of spend_scope_values in modules/policy/policy.json: user, workspace, none."
  }
}

variable "user_spend_limits" {
  description = "Per user spend limits: user ID => amount in minor units of the billing currency as a string (\"50000\" = $500.00). Only when spend_scope is \"user\"."
  type        = map(string)
  default     = {}

  validation {
    condition     = alltrue([for amount in values(var.user_spend_limits) : can(regex("^[0-9]+$", amount))])
    error_message = "user_spend_limits amounts must be non-negative integer strings, for example \"50000\"."
  }

  validation {
    condition     = var.spend_scope == "user" || length(var.user_spend_limits) == 0
    error_message = "user_spend_limits must be empty unless spend_scope is \"user\"."
  }
}

variable "period" {
  description = "Window the user spend limits reset over: \"daily\", \"weekly\" or \"monthly\"."
  type        = string
  default     = "monthly"

  validation {
    condition     = contains(["daily", "weekly", "monthly"], var.period)
    error_message = "period must be \"daily\", \"weekly\" or \"monthly\"."
  }
}
