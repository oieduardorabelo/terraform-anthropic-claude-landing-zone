# Acme Corp Claude Platform org (SIMULATION: all IDs are fake).
globals {
  anthropic_organization_id = "11111111-2222-3333-4444-555555555555"

  # Where state lives: gitlab | s3.
  state_backend   = "s3"
  s3_state_bucket = "acme-terraform-state"
  s3_state_region = "ap-southeast-2"

  # CI that runs workspace pipelines (ci-federation module): gitlab | github.
  ci_platform   = "github"
  ci_issuer_url = "https://token.actions.githubusercontent.com"
}
