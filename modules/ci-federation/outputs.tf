output "ci_env" {
  description = "Non-secret values the pipeline needs for the token exchange, keyed by the Anthropic SDK env var name. Add ANTHROPIC_ORGANIZATION_ID yourself."
  value = {
    ANTHROPIC_FEDERATION_RULE_ID = anthropic_federation_rule.this.id
    ANTHROPIC_SERVICE_ACCOUNT_ID = anthropic_service_account.this.id
    ANTHROPIC_WORKSPACE_ID       = var.workspace_id
  }
}
