# org-baseline

Org-wide settings every customer org gets: Compliance API, telemetry export, org webhook, CMEK key and user spend limits.

## Resources

| Resource | When |
|---|---|
| `anthropic_compliance_settings.this` | always |
| `anthropic_beta_telemetry_destination.this` | `telemetry != null` |
| `anthropic_beta_organization_webhook.this` | `organization_webhook != null` |
| `anthropic_external_key.this` | `external_key != null` |
| `anthropic_beta_spend_limit.user` | one per entry in `user_spend_limits` |

## Inputs

| Name | Type | Default | Notes |
|---|---|---|---|
| `compliance_api` | `"enabled"` \| `"disabled"` | required | You must choose. |
| `telemetry` | object or null | `null` | `endpoint_url`, `workspaces` (`"all"`, `"include"`, `"exclude"`), `workspace_ids`, `headers_wo_version`. |
| `telemetry_headers_wo` | map(string), sensitive, ephemeral | `null` | Collector auth headers. Never stored in state. Bump `telemetry.headers_wo_version` on every change. |
| `organization_webhook` | object or null | `null` | `url` (https), `enabled_events` (at least one), `name`. |
| `external_key` | object or null | `null` | `kms_arn` (full AWS KMS key ARN, no alias), `display_name`. |
| `spend_scope` | `"user"` \| `"workspace"` \| `"none"` | required | From the policy module (`spend_scope_values` in `modules/policy/policy.json`). Enterprise = `"user"`, Console = `"none"` by default. |
| `user_spend_limits` | map(string) | `{}` | user ID => amount in minor units, e.g. `"50000"` = $500.00. Only when `spend_scope = "user"`. |
| `period` | `"daily"` \| `"weekly"` \| `"monthly"` | `"monthly"` | Reset window for user limits. |

## Outputs

None. Nothing reads them yet. Find IDs with `terraform state show`.

## Example

```hcl
module "org_baseline" {
  source = "../../modules/org-baseline"

  compliance_api = "enabled"
  spend_scope    = module.policy.spend_scope

  telemetry = {
    endpoint_url       = "https://otel.example.com/otlp"
    workspaces         = "all"
    headers_wo_version = 1
  }
  telemetry_headers_wo = { authorization = "Bearer ${ephemeral.aws_secretsmanager_secret_version.otel.secret_string}" }

  user_spend_limits = { "user_01abc" = "50000" }
  period            = "monthly"
}
```

## Warnings

- **Compliance API**: destroying the resource does not turn the API off. Apply `compliance_api = "disabled"` first, then remove it.
- **Telemetry headers**: if you change the scheme, host or port of `endpoint_url`, also bump `headers_wo_version` in the same apply, or the API drops all headers.
- **Webhook**: Anthropic must enable the feature for your org, or the API returns 404. The signing secret is not in state. After create (and after any replace), call `POST /v1/organizations/webhooks/{webhook_endpoint_id}/regenerate_signing_secret` with the resource `id` (`terraform state show 'module.org_baseline.anthropic_beta_organization_webhook.this[0]'`) and store the secret.
- **Webhook credential**: an `org:admin` federation token (the CI pipeline) can manage org webhooks only if its rule's workspace is the org default workspace. Otherwise the API returns 404. An `ant auth login` with `org:admin` is not tied to a workspace. Source: [Workspace pin](https://platform.claude.com/docs/en/cli-sdks-libraries/sdks/terraform/behavior#workspace-pin) and the `anthropic_beta_organization_webhook` provider docs. Deliveries can start before you do this.
- **CMEK**: Anthropic must enable the feature for your org, or the API returns 404. `geo` only supports `"us"` (the module sets it). Once a workspace uses the key (`external_key_id`), the key is write-once: you cannot change or delete it.
- **Spend limits**: changing `period` deletes the old limit before it creates the new one. If the create fails, no limit is in place until the next good apply. If a limit already exists for the same user and period, Terraform takes it over and changes its amount.

## Not managed here

- **RBAC groups** (`anthropic_rbac_group`, `anthropic_rbac_group_member`). The provider docs say RBAC resources need an Enterprise Admin API key with that feature's scopes ([Authentication](https://registry.terraform.io/providers/anthropics/anthropic/0.1.0/docs#authentication)). This pipeline signs in with an `org:admin` federation profile, so it can not manage them. Manage RBAC groups in the admin settings, or in a separate root that uses an Enterprise Admin API key.
