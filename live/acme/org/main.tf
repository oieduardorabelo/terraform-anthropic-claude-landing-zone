locals {
  config = yamldecode(file("${path.module}/workspaces.yaml"))

  # Workspaces that ask for their own CI identity.
  workspaces_with_ci = { for key, ws in local.config.workspaces : key => ws if try(ws.ci, null) != null }
}

module "policy" {
  source = "../../../modules/policy"

  org_plan = local.config.org_plan
}

module "workspace" {
  source   = "../../../modules/workspace"
  for_each = local.config.workspaces

  name             = each.value.name
  tier_name        = each.value.tier
  tier_policy      = module.policy.tiers[each.value.tier]
  spend_scope      = module.policy.spend_scope
  members          = try(each.value.members, {})
  service_accounts = try(each.value.service_accounts, {})
  tags             = try(each.value.tags, {})
}

# A pipeline identity per workspace (workspace:developer), for app and agent
# pipelines. The org-level Terraform pipeline itself uses the org:admin rule
# made by hand once (docs/bootstrap.md).
module "workspace_ci" {
  source   = "../../../modules/ci-federation"
  for_each = local.workspaces_with_ci

  ci_platform          = local.ci_platform
  issuer_url           = local.ci_issuer_url
  audience             = local.oidc_audience
  repository           = each.value.ci.repository
  repository_id        = each.value.ci.repository_id
  owner_id             = each.value.ci.owner_id
  branch               = each.value.ci.branch
  events               = try(each.value.ci.events, null)
  workspace_id         = module.workspace[each.key].id
  service_account_name = "${each.key}-ci"
}

module "org_baseline" {
  source = "../../../modules/org-baseline"

  compliance_api = "enabled"
  spend_scope    = module.policy.spend_scope
}

output "workspace_ci_env" {
  description = "Non-secret values each workspace pipeline needs to log in."
  value       = { for key, ci in module.workspace_ci : key => ci.ci_env }
}
