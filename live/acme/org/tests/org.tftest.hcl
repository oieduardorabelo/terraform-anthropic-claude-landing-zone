# End to end, offline: workspaces.yaml -> policy -> workspace, ci-federation, org-baseline.
mock_provider "anthropic" {
  mock_resource "anthropic_workspace" {
    defaults = {
      id = "wrkspc_01MockMockMockMockMockMock"
    }
  }
}

run "example_org_plans" {
  command = plan

  assert {
    condition     = length(module.workspace) == 4
    error_message = "All four Acme workspaces must be planned."
  }

  assert {
    condition     = keys(module.workspace_ci) == ["payments-dev"]
    error_message = "Only workspaces with a ci block get a pipeline identity."
  }

  assert {
    condition     = module.policy.spend_scope == "none"
    error_message = "Claude Platform orgs (console) default to no spend limits through the API (early access)."
  }
}
