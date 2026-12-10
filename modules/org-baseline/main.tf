locals {
  # Per-state rules for telemetry.workspaces. Variable validation reads this.
  telemetry_coverage = {
    all     = { needs_workspace_ids = false }
    include = { needs_workspace_ids = true }
    exclude = { needs_workspace_ids = true }
  }

  # Provider `workspaces` value per state, keyed the same way.
  telemetry_workspaces = {
    all     = { all = {} }
    include = { include = { workspace_ids = try(var.telemetry.workspace_ids, []) } }
    exclude = { exclude = { workspace_ids = try(var.telemetry.workspace_ids, []) } }
  }

  # Same rules file as the policy module (valid spend scopes).
  policy = jsondecode(file("${path.module}/../policy/policy.json"))
}

resource "anthropic_compliance_settings" "this" {
  state = var.compliance_api
}

resource "anthropic_beta_telemetry_destination" "this" {
  count = var.telemetry == null ? 0 : 1

  endpoint_url       = var.telemetry.endpoint_url
  workspaces         = local.telemetry_workspaces[var.telemetry.workspaces]
  headers_wo         = var.telemetry_headers_wo
  headers_wo_version = var.telemetry.headers_wo_version
}

resource "anthropic_beta_organization_webhook" "this" {
  count = var.organization_webhook == null ? 0 : 1

  url            = var.organization_webhook.url
  enabled_events = var.organization_webhook.enabled_events
  name           = var.organization_webhook.name
}

resource "anthropic_external_key" "this" {
  count = var.external_key == null ? 0 : 1

  display_name = var.external_key.display_name
  geo          = "us" # only value the API supports

  provider_config = {
    aws = {
      kms_arn = var.external_key.kms_arn
    }
  }
}

resource "anthropic_beta_spend_limit" "user" {
  for_each = var.user_spend_limits

  amount = each.value
  period = var.period

  scope = {
    user = {
      user_id = each.key
    }
  }
}
