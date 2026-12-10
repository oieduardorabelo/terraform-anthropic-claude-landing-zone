mock_provider "anthropic" {
  mock_resource "anthropic_workspace" {
    defaults = {
      id = "wrkspc_test"
    }
  }
}

variables {
  name      = "team-a-prod"
  tier_name = "prod"
  tier_policy = {
    display_color           = "#ef4444"
    allowed_workspace_roles = ["workspace_restricted_developer", "workspace_user"]
    workspace_spend_cents   = "200000"
  }
  spend_scope = "workspace"
  members = {
    "user_alice" = "workspace_restricted_developer"
    "user_bob"   = "workspace_user"
  }
  service_accounts = {
    "svac_ci" = "workspace_admin"
  }
}

run "good_members_plan" {
  command = plan

  variables {
    spend_scope = "workspace"
  }

  assert {
    condition     = length(anthropic_workspace_member.this) == 2
    error_message = "Expected 2 members."
  }

  assert {
    condition     = anthropic_workspace_member.this["user_alice"].workspace_role == "workspace_restricted_developer"
    error_message = "Member role not passed through."
  }

  assert {
    condition     = anthropic_workspace_service_account.this["svac_ci"].workspace_role == "workspace_admin"
    error_message = "Service account may hold workspace_admin."
  }

  assert {
    condition     = anthropic_workspace.this.display_color == "#ef4444"
    error_message = "display_color must come from tier_policy."
  }

  assert {
    condition     = anthropic_workspace.this.tags["tier"] == "prod"
    error_message = "tier tag must be set."
  }
}

run "workspace_scope_creates_spend_limit" {
  variables {
    spend_scope = "workspace"
  }

  assert {
    condition     = length(anthropic_beta_spend_limit.this) == 1
    error_message = "workspace scope must create one spend limit."
  }

  assert {
    condition     = anthropic_beta_spend_limit.this[0].scope.workspace.workspace_id == "wrkspc_test"
    error_message = "Spend limit must target this workspace."
  }

  assert {
    condition     = anthropic_beta_spend_limit.this[0].amount == "200000"
    error_message = "Spend limit amount must come from tier_policy."
  }
}

run "console_default_none_skips_spend_limit" {
  command = plan

  variables {
    spend_scope = "none"
  }

  assert {
    condition     = length(anthropic_beta_spend_limit.this) == 0
    error_message = "Console default (none scope) must not create a workspace spend limit."
  }
}

run "enterprise_skips_spend_limit" {
  command = plan

  variables {
    spend_scope = "user"
  }

  assert {
    condition     = length(anthropic_beta_spend_limit.this) == 0
    error_message = "Enterprise (user scope) must not create a workspace spend limit."
  }
}

run "prod_rejects_workspace_developer_member" {
  command = plan

  variables {
    spend_scope = "workspace"
    members = {
      "user_carol" = "workspace_developer"
    }
  }

  expect_failures = [var.members]
}

run "bad_service_account_role_fails" {
  command = plan

  variables {
    spend_scope = "workspace"
    service_accounts = {
      "svac_ci" = "workspace_billing"
    }
  }

  expect_failures = [var.service_accounts]
}

run "extra_tags_kept_tier_set" {
  command = plan

  variables {
    spend_scope = "workspace"
    tags        = { owner = "ops" }
  }

  assert {
    condition     = anthropic_workspace.this.tags == tomap({ owner = "ops", tier = "prod" })
    error_message = "Extra tags must be kept and tier added."
  }
}

run "tier_tag_reserved" {
  command = plan

  variables {
    spend_scope = "workspace"
    tags        = { tier = "other" }
  }

  expect_failures = [var.tags]
}

run "bad_tier_name_fails" {
  command = plan

  variables {
    tier_name = "staging"
  }

  expect_failures = [var.tier_name]
}

run "bad_spend_scope_fails" {
  command = plan

  variables {
    spend_scope = "console"
  }

  expect_failures = [var.spend_scope]
}
