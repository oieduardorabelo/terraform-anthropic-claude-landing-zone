mock_provider "anthropic" {}

variables {
  ci_platform          = "github"
  repository           = "example-org/infra"
  repository_id        = "123456"
  owner_id             = "7890"
  workspace_id         = "wrkspc_01AbCdEf23GhIj"
  service_account_name = "infra-ci"
}

run "github_happy_path" {
  command = plan

  assert {
    condition     = anthropic_federation_issuer.this.issuer_url == "https://token.actions.githubusercontent.com"
    error_message = "github must default to the GitHub Actions issuer."
  }

  assert {
    condition = anthropic_federation_rule.this.match.claims == tomap({
      repository          = "example-org/infra"
      repository_id       = "123456"
      repository_owner_id = "7890"
      ref                 = "refs/heads/main"
    })
    error_message = "github match claims are wrong."
  }

  assert {
    condition     = anthropic_federation_rule.this.match.condition == "claims.event_name in [\"push\",\"workflow_dispatch\",\"schedule\"]"
    error_message = "github rule must pin the default events (no pull_request_target)."
  }

  assert {
    condition     = anthropic_federation_rule.this.match.subject_prefix == null && anthropic_federation_rule.this.match.audience == null
    error_message = "github rule must not set subject_prefix, and audience stays null by default."
  }

  assert {
    condition     = anthropic_federation_rule.this.oauth_scope == "workspace:developer"
    error_message = "oauth_scope must be workspace:developer."
  }

  assert {
    condition     = anthropic_federation_rule.this.workspace_id == "wrkspc_01AbCdEf23GhIj"
    error_message = "rule must bind to the one workspace."
  }

  assert {
    condition     = anthropic_service_account.this.organization_role == "developer"
    error_message = "service account must be developer."
  }

  assert {
    condition     = anthropic_workspace_service_account.this.workspace_role == "workspace_developer"
    error_message = "membership must be workspace_developer."
  }

  assert {
    condition     = anthropic_federation_issuer.this.name == "infra-ci-issuer" && anthropic_federation_rule.this.name == "infra-ci-rule"
    error_message = "issuer and rule names must derive from service_account_name."
  }
}

run "github_custom_branch_and_audience" {
  command = plan

  variables {
    branch   = "release"
    audience = "https://api.anthropic.com"
  }

  assert {
    condition     = anthropic_federation_rule.this.match.claims["ref"] == "refs/heads/release"
    error_message = "github ref claim must use the branch input."
  }

  assert {
    condition     = anthropic_federation_rule.this.match.audience == "https://api.anthropic.com"
    error_message = "audience must pass through."
  }
}

run "github_apply_outputs" {
  command = apply

  assert {
    condition     = output.ci_env["ANTHROPIC_FEDERATION_RULE_ID"] == anthropic_federation_rule.this.id && output.ci_env["ANTHROPIC_SERVICE_ACCOUNT_ID"] == anthropic_service_account.this.id
    error_message = "ci_env must carry the rule and service account IDs."
  }

  assert {
    condition     = output.ci_env["ANTHROPIC_WORKSPACE_ID"] == "wrkspc_01AbCdEf23GhIj"
    error_message = "ci_env must carry the workspace ID."
  }
}

run "gitlab_happy_path" {
  command = plan

  variables {
    ci_platform = "gitlab"
    issuer_url  = "https://gitlab.example.com"
    repository  = "platform/sub/infra"
    audience    = "https://api.anthropic.com"
  }

  assert {
    condition     = anthropic_federation_issuer.this.issuer_url == "https://gitlab.example.com"
    error_message = "gitlab must use the given issuer_url."
  }

  assert {
    condition = anthropic_federation_rule.this.match.claims == tomap({
      project_path  = "platform/sub/infra"
      project_id    = "123456"
      namespace_id  = "7890"
      ref           = "main"
      ref_type      = "branch"
      ref_protected = "true"
    })
    error_message = "gitlab match claims are wrong."
  }

  assert {
    condition     = anthropic_federation_rule.this.match.condition == "claims.pipeline_source in [\"push\",\"web\",\"schedule\"]"
    error_message = "gitlab rule must pin the default events (no merge_request_event)."
  }

  assert {
    condition     = anthropic_federation_rule.this.match.audience == "https://api.anthropic.com"
    error_message = "gitlab audience must pass through."
  }
}

run "gitlab_without_issuer_url_fails" {
  command = plan

  variables {
    ci_platform = "gitlab"
    repository  = "platform/infra"
  }

  expect_failures = [var.issuer_url]
}

run "issuer_url_not_https_fails" {
  command = plan

  variables {
    issuer_url = "http://token.actions.githubusercontent.com"
  }

  expect_failures = [var.issuer_url]
}

run "bad_ci_platform_fails" {
  command = plan

  variables {
    ci_platform = "jenkins"
  }

  expect_failures = [var.ci_platform]
}

run "bad_service_account_name_fails" {
  command = plan

  variables {
    service_account_name = "Infra_CI"
  }

  expect_failures = [var.service_account_name]
}

run "wildcard_repository_fails" {
  command = plan

  variables {
    repository = "example-org/*"
  }

  expect_failures = [var.repository]
}

run "empty_repository_fails" {
  command = plan

  variables {
    repository = ""
  }

  expect_failures = [var.repository]
}

run "github_repository_without_owner_fails" {
  command = plan

  variables {
    repository = "infra"
  }

  expect_failures = [var.repository]
}

run "wildcard_branch_fails" {
  command = plan

  variables {
    branch = "release/*"
  }

  expect_failures = [var.branch]
}

run "bad_workspace_id_fails" {
  command = plan

  variables {
    workspace_id = "default"
  }

  expect_failures = [var.workspace_id]
}

run "wildcard_audience_fails" {
  command = plan

  variables {
    audience = "*"
  }

  expect_failures = [var.audience]
}

run "custom_events" {
  command = plan

  variables {
    events = ["push"]
  }

  assert {
    condition     = anthropic_federation_rule.this.match.condition == "claims.event_name in [\"push\"]"
    error_message = "events must replace the platform default."
  }
}

run "empty_events_fails" {
  command = plan

  variables {
    events = []
  }

  expect_failures = [var.events]
}

run "wildcard_event_fails" {
  command = plan

  variables {
    events = ["*"]
  }

  expect_failures = [var.events]
}

run "non_numeric_repository_id_fails" {
  command = plan

  variables {
    repository_id = "example-org/infra"
  }

  expect_failures = [var.repository_id]
}

run "non_numeric_owner_id_fails" {
  command = plan

  variables {
    owner_id = "example-org"
  }

  expect_failures = [var.owner_id]
}
