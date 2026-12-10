locals {
  # Fixed values. Terraform (an OAuth caller) can only create rules with
  # workspace:developer or workspace:inference. org:admin rules must be made
  # in the Claude Console. See README "Why not org:admin".
  oauth_scope       = "workspace:developer"
  organization_role = "developer"
  workspace_role    = "workspace_developer"

  # One row per ci_platform. Pure data: no var references, so variable
  # validations can read it.
  # Claim names: GitHub https://docs.github.com/en/actions/reference/security/oidc
  #              GitLab https://docs.gitlab.com/ci/secrets/id_token_authentication/
  platforms = {
    github = {
      default_issuer_url = "https://token.actions.githubusercontent.com"
      repository_pattern = "^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$"
      repository_claim   = "repository"
      ref_prefix         = "refs/heads/"
      extra_claims       = {}
    }
    gitlab = {
      default_issuer_url = null # self-managed hosts differ, so issuer_url is required
      repository_pattern = "^[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)+$"
      repository_claim   = "project_path"
      ref_prefix         = ""
      extra_claims = {
        ref_type      = "branch"
        ref_protected = "true"
      }
    }
  }

  platform   = local.platforms[var.ci_platform]
  issuer_url = coalesce(var.issuer_url, local.platform.default_issuer_url)

  match_claims = merge(local.platform.extra_claims, {
    (local.platform.repository_claim) = var.repository
    ref                               = "${local.platform.ref_prefix}${var.branch}"
  })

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
    claims   = local.match_claims
    audience = var.audience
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
