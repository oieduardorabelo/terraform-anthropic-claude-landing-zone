terraform {
  required_version = ">= 1.11"

  required_providers {
    anthropic = {
      source  = "anthropics/anthropic"
      version = "= 0.1.0"
    }
  }
}

# Signs in with an `ant` profile that has the org:admin scope
# (`ant auth login --profile admin --scope org:admin`). Not an Admin API key:
# the API refuses Admin API keys for service accounts and workspace service
# accounts. Setting `profile` makes the provider ignore ANTHROPIC_API_KEY and
# ANTHROPIC_AUTH_TOKEN.
provider "anthropic" {
  organization_id = var.organization_id
  profile         = var.profile
}
