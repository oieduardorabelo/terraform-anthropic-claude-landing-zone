# Read-only: no resources. `terraform apply` here only reads data sources.
#
# Gap: provider 0.1.0 has no data source that lists workspace members or
# workspace service accounts. fetch-memberships.ts adds them to org.json
# afterwards (Admin API, read-only, org:admin token).

data "anthropic_workspaces" "active" {
  include_archived = false
  include_default  = false
}

# Same list plus the org default workspace. The difference tells us which one
# is the default, so generate.ts can skip it.
data "anthropic_workspaces" "with_default" {
  include_archived = false
  include_default  = true
}

data "anthropic_organization_users" "all" {}

data "anthropic_service_accounts" "all" {
  include_archived = false
}

# Pipeline identities made by modules/ci-federation: generate.ts matches
# issuer + service account + rule back to a workspace `ci:` block.
data "anthropic_federation_issuers" "all" {
  include_archived = false
}

data "anthropic_federation_rules" "all" {
  include_archived = false
}

locals {
  non_default_ids = toset([for w in data.anthropic_workspaces.active.items : w.id])
}

output "org" {
  description = "Org snapshot for generate.ts. Save with: terraform output -json org > org.json"
  value = {
    workspaces = [
      for w in data.anthropic_workspaces.with_default.items : {
        id            = w.id
        name          = w.name
        display_color = w.display_color
        tags          = w.tags == null ? {} : w.tags
        is_default    = !contains(local.non_default_ids, w.id)
      }
    ]
    # email: readable comments in workspaces.yaml.
    # role: org role. generate.ts skips workspace members who are org admins
    # or billing members (they hold a role in every workspace already).
    users            = { for u in data.anthropic_organization_users.all.items : u.id => { email = u.email, role = u.role } }
    service_accounts = { for s in data.anthropic_service_accounts.all.items : s.id => s.name }
    federation_issuers = {
      for i in data.anthropic_federation_issuers.all.items : i.id => { name = i.name, issuer_url = i.issuer_url }
    }
    federation_rules = [
      for r in data.anthropic_federation_rules.all.items : {
        id                 = r.id
        name               = r.name
        issuer_id          = r.issuer_id
        oauth_scope        = r.oauth_scope
        workspace_ids      = r.workspace_ids == null ? [] : r.workspace_ids
        all_workspaces     = r.applies_to_all_workspaces == true
        service_account_id = try(r.target.service_account.service_account_id, null)
        claims             = r.match.claims == null ? {} : r.match.claims
        condition          = r.match.condition
      }
    ]
  }
}
