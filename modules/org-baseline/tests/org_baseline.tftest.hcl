mock_provider "anthropic" {}

variables {
  compliance_api = "enabled"
  spend_scope    = "none"
}

run "minimal_compliance_only" {
  command = plan

  assert {
    condition     = anthropic_compliance_settings.this.state == "enabled"
    error_message = "compliance state should be enabled"
  }

  assert {
    condition = (
      length(anthropic_beta_telemetry_destination.this) == 0 &&
      length(anthropic_beta_organization_webhook.this) == 0 &&
      length(anthropic_external_key.this) == 0 &&
      length(anthropic_beta_spend_limit.user) == 0
    )
    error_message = "minimal config should create only compliance settings"
  }
}

run "bad_compliance_value" {
  command = plan
  variables { compliance_api = "on" }
  expect_failures = [var.compliance_api]
}

run "telemetry_all_workspaces" {
  command = plan

  variables {
    telemetry = {
      endpoint_url = "https://otel.example.com:443/otlp"
      workspaces   = "all"
    }
  }

  assert {
    condition     = length(anthropic_beta_telemetry_destination.this) == 1
    error_message = "telemetry destination should be planned"
  }

  assert {
    condition     = anthropic_beta_telemetry_destination.this[0].workspaces.all != null && anthropic_beta_telemetry_destination.this[0].workspaces.include == null
    error_message = "workspaces should be all"
  }
}

run "telemetry_include_list" {
  command = plan

  variables {
    telemetry = {
      endpoint_url  = "https://otel.example.com"
      workspaces    = "include"
      workspace_ids = ["wrkspc_a", "wrkspc_b"]
    }
  }

  assert {
    condition     = anthropic_beta_telemetry_destination.this[0].workspaces.include.workspace_ids == toset(["wrkspc_a", "wrkspc_b"])
    error_message = "include list should be passed through"
  }
}

run "telemetry_headers_ephemeral_accepted" {
  command = plan

  variables {
    telemetry = {
      endpoint_url       = "https://otel.example.com"
      workspaces         = "all"
      headers_wo_version = 1
    }
    telemetry_headers_wo = { authorization = "Bearer secret" }
  }

  assert {
    condition     = anthropic_beta_telemetry_destination.this[0].headers_wo == null
    error_message = "headers_wo must not be stored in plan or state"
  }

  assert {
    condition     = anthropic_beta_telemetry_destination.this[0].headers_wo_version == 1
    error_message = "headers_wo_version should be set"
  }
}

run "telemetry_headers_need_version" {
  command = plan

  variables {
    telemetry = {
      endpoint_url = "https://otel.example.com"
      workspaces   = "all"
    }
    telemetry_headers_wo = { authorization = "Bearer secret" }
  }

  expect_failures = [var.telemetry_headers_wo]
}

run "telemetry_http_fails" {
  command = plan
  variables {
    telemetry = { endpoint_url = "http://otel.example.com", workspaces = "all" }
  }
  expect_failures = [var.telemetry]
}

run "telemetry_ip_fails" {
  command = plan
  variables {
    telemetry = { endpoint_url = "https://10.0.0.1", workspaces = "all" }
  }
  expect_failures = [var.telemetry]
}

run "telemetry_query_fails" {
  command = plan
  variables {
    telemetry = { endpoint_url = "https://otel.example.com/otlp?x=1", workspaces = "all" }
  }
  expect_failures = [var.telemetry]
}

run "telemetry_other_port_fails" {
  command = plan
  variables {
    telemetry = { endpoint_url = "https://otel.example.com:4318", workspaces = "all" }
  }
  expect_failures = [var.telemetry]
}

run "telemetry_bad_coverage_fails" {
  command = plan
  variables {
    telemetry = { endpoint_url = "https://otel.example.com", workspaces = "some" }
  }
  expect_failures = [var.telemetry]
}

run "telemetry_all_with_ids_fails" {
  command = plan
  variables {
    telemetry = { endpoint_url = "https://otel.example.com", workspaces = "all", workspace_ids = ["wrkspc_a"] }
  }
  expect_failures = [var.telemetry]
}

run "telemetry_include_without_ids_fails" {
  command = plan
  variables {
    telemetry = { endpoint_url = "https://otel.example.com", workspaces = "include" }
  }
  expect_failures = [var.telemetry]
}

run "webhook_and_external_key" {
  command = plan

  variables {
    organization_webhook = {
      url            = "https://hooks.example.com/anthropic"
      enabled_events = ["workspace.created"]
    }
    external_key = {
      kms_arn = "arn:aws:kms:us-east-1:123456789012:key/1234abcd-12ab-34cd-56ef-1234567890ab"
    }
  }

  assert {
    condition     = length(anthropic_beta_organization_webhook.this) == 1 && length(anthropic_external_key.this) == 1
    error_message = "webhook and external key should be planned"
  }

  assert {
    condition     = anthropic_external_key.this[0].geo == "us"
    error_message = "geo must be us"
  }
}

run "webhook_http_fails" {
  command = plan
  variables {
    organization_webhook = { url = "http://hooks.example.com", enabled_events = ["workspace.created"] }
  }
  expect_failures = [var.organization_webhook]
}

run "webhook_no_events_fails" {
  command = plan
  variables {
    organization_webhook = { url = "https://hooks.example.com", enabled_events = [] }
  }
  expect_failures = [var.organization_webhook]
}

run "external_key_alias_fails" {
  command = plan
  variables {
    external_key = { kms_arn = "arn:aws:kms:us-east-1:123456789012:alias/my-key" }
  }
  expect_failures = [var.external_key]
}

run "user_spend_limits" {
  command = plan

  variables {
    spend_scope       = "user"
    period            = "weekly"
    user_spend_limits = { user_a = "50000", user_b = "0" }
  }

  assert {
    condition     = length(anthropic_beta_spend_limit.user) == 2
    error_message = "two user limits expected"
  }

  assert {
    condition = (
      anthropic_beta_spend_limit.user["user_a"].amount == "50000" &&
      anthropic_beta_spend_limit.user["user_a"].period == "weekly" &&
      anthropic_beta_spend_limit.user["user_a"].scope.user.user_id == "user_a"
    )
    error_message = "user limit fields wrong"
  }
}

run "user_spend_limits_with_workspace_scope_fails" {
  command = plan
  variables {
    spend_scope       = "workspace"
    user_spend_limits = { user_a = "50000" }
  }
  expect_failures = [var.user_spend_limits]
}

run "user_spend_limits_with_none_scope_fails" {
  command = plan
  variables {
    spend_scope       = "none"
    user_spend_limits = { user_a = "50000" }
  }
  expect_failures = [var.user_spend_limits]
}

run "bad_amount_fails" {
  command = plan
  variables {
    spend_scope       = "user"
    user_spend_limits = { user_a = "500.00", user_b = "-1" }
  }
  expect_failures = [var.user_spend_limits]
}

run "bad_spend_scope_fails" {
  command = plan
  variables { spend_scope = "enterprise" }
  expect_failures = [var.spend_scope]
}

run "bad_period_fails" {
  command = plan
  variables { period = "yearly" }
  expect_failures = [var.period]
}
