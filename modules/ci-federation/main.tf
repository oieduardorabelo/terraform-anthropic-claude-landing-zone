locals {
  # Fixed values. Terraform (an OAuth caller) can only create rules with
  # workspace:developer or workspace:inference. org:admin rules must be made
  # in the Claude Console. See README "Why not org:admin".
  # Kept in platforms.json ("fixed"), which the import script reads too.
  ci_facts          = jsondecode(file("${path.module}/platforms.json"))
  oauth_scope       = local.ci_facts.fixed.oauth_scope
  organization_role = local.ci_facts.fixed.organization_role
  workspace_role    = local.ci_facts.fixed.workspace_role

  # One row per ci_platform. Pure data: no var references, so variable
  # validations can read it.
  platforms = local.ci_facts.platforms

  platform   = local.platforms[var.ci_platform]
  issuer_url = coalesce(var.issuer_url, local.platform.default_issuer_url)

  match_claims = merge(local.platform.extra_claims, {
    (local.platform.repository_claim)    = var.repository
    (local.platform.repository_id_claim) = var.repository_id
    (local.platform.owner_id_claim)      = var.owner_id
    ref                                  = "${local.platform.ref_prefix}${var.branch}"
  })

  events = coalesce(var.events, local.platform.default_events)

  # A JSON list of strings is also a CEL list literal.
  match_condition = "claims.${local.platform.event_claim} in ${jsonencode(local.events)}"

  description = "CI ${var.ci_platform}: ${var.repository} branch ${var.branch}"
}

resource "anthropic_federation_issuer" "this" {
  name       = "${var.service_account_name}-issuer"
  issuer_url = local.issuer_url
}

resource "anthropic_service_account" "this" {
  name              = var.service_account_name
  description       = local.description
  organization_role = local.organization_role
}

# Every service account is only an implicit workspace_user in the default
# workspace. Give it an explicit developer membership in the target workspace.
resource "anthropic_workspace_service_account" "this" {
  workspace_id       = var.workspace_id
  service_account_id = anthropic_service_account.this.id
  workspace_role     = local.workspace_role
}

resource "anthropic_federation_rule" "this" {
  name        = "${var.service_account_name}-rule"
  description = local.description
  issuer_id   = anthropic_federation_issuer.this.id

  match = {
    claims    = local.match_claims
    condition = local.match_condition
    audience  = var.audience
  }

  oauth_scope  = local.oauth_scope
  workspace_id = var.workspace_id

  target = {
    service_account = {
      service_account_id = anthropic_service_account.this.id
    }
  }

  depends_on = [anthropic_workspace_service_account.this]
}
