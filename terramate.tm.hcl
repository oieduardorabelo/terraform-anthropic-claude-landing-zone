# Terramate root config. One source for the provider pin, backend and
# provider blocks: every stack below gets them generated.
terramate {
  required_version = ">= 0.17.0"

  config {
    git {
      default_branch = "main"
    }
    run {
      env {
        TF_IN_AUTOMATION = "1"
      }
    }
  }
}

globals {
  # The aud claim CI tokens carry. The pipelines (.gitlab-ci.yml,
  # .github/workflows) must request this same value.
  anthropic_oidc_audience = "https://api.anthropic.com"

  terraform_required_version = ">= 1.11"
  anthropic_provider_source  = "anthropics/anthropic"
  anthropic_provider_version = "= 0.1.0"
}

# Where state lives: one state type, one generate block per state.
# gitlab = GitLab-managed Terraform state; s3 = S3 bucket with native locking.
assert {
  assertion = tm_contains(["gitlab", "s3"], global.state_backend)
  message   = "global.state_backend must be one of: gitlab, s3"
}

generate_hcl "_terramate_generated_terraform.tf" {
  content {
    terraform {
      required_version = global.terraform_required_version

      required_providers {
        anthropic = {
          source  = global.anthropic_provider_source
          version = global.anthropic_provider_version
        }
      }
    }

    provider "anthropic" {
      organization_id = global.anthropic_organization_id
    }
  }
}

generate_hcl "_terramate_generated_backend.tf" {
  condition = global.state_backend == "gitlab"

  content {
    # GitLab-managed Terraform state, one state per stack.
    # Credentials come from TF_HTTP_USERNAME / TF_HTTP_PASSWORD (CI_JOB_TOKEN in GitLab CI).
    terraform {
      backend "http" {
        address        = "${global.gitlab_api_url}/projects/${global.gitlab_project_id}/terraform/state/${terramate.stack.name}"
        lock_address   = "${global.gitlab_api_url}/projects/${global.gitlab_project_id}/terraform/state/${terramate.stack.name}/lock"
        unlock_address = "${global.gitlab_api_url}/projects/${global.gitlab_project_id}/terraform/state/${terramate.stack.name}/lock"
        lock_method    = "POST"
        unlock_method  = "DELETE"
        retry_wait_min = 5
      }
    }
  }
}

generate_hcl "_terramate_generated_backend.tf" {
  condition = global.state_backend == "s3"

  content {
    # S3 state, one key per stack. Encrypted, with S3 native locking.
    # Credentials: the usual AWS chain (in GitHub Actions: OIDC role, see the workflow).
    terraform {
      backend "s3" {
        bucket       = global.s3_state_bucket
        key          = "claude-org/${terramate.stack.name}.tfstate"
        region       = global.s3_state_region
        encrypt      = true
        use_lockfile = true
      }
    }
  }
}

# Values the Terraform code reads from globals, so they have one source.
generate_hcl "_terramate_generated_locals.tf" {
  content {
    locals {
      ci_platform   = global.ci_platform
      ci_issuer_url = global.ci_issuer_url
      oidc_audience = global.anthropic_oidc_audience
    }
  }
}
