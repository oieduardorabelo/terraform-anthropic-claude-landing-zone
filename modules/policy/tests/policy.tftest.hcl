mock_provider "anthropic" {}

run "enterprise_uses_user_scope" {
  command = plan

  variables {
    org_plan = "enterprise"
  }

  assert {
    condition     = output.spend_scope == "user"
    error_message = "enterprise must map to user spend scope."
  }
}

run "console_defaults_to_no_spend_limit" {
  command = plan

  variables {
    org_plan = "console"
  }

  assert {
    condition     = output.spend_scope == "none"
    error_message = "console must map to none (workspace limits through the API are early access)."
  }

  assert {
    condition     = toset(keys(output.tiers)) == toset(["sandbox", "dev", "prod"])
    error_message = "tiers must be sandbox, dev, prod."
  }

  assert {
    condition     = !contains(output.tiers["prod"].allowed_workspace_roles, "workspace_developer")
    error_message = "prod must not allow workspace_developer."
  }
}

run "policy_json_lists_all_scopes_and_roles" {
  command = plan

  variables {
    org_plan = "console"
  }

  assert {
    condition     = toset(local.spend_scope_values) == toset(["user", "workspace", "none"])
    error_message = "spend_scope_values must keep user, workspace and none (workspace stays valid even if no plan maps to it)."
  }

  assert {
    condition     = toset(local.workspace_roles) == toset(["workspace_admin", "workspace_developer", "workspace_restricted_developer", "workspace_user"])
    error_message = "workspace_roles must list every provider workspace_role."
  }
}

run "bad_org_plan_fails" {
  command = plan

  variables {
    org_plan = "team"
  }

  expect_failures = [var.org_plan]
}
