variable "ci_platform" {
  description = "CI system that signs the OIDC token. One of: github, gitlab."
  type        = string

  validation {
    condition     = contains(keys(local.platforms), var.ci_platform)
    error_message = "ci_platform must be one of: github, gitlab."
  }
}

variable "issuer_url" {
  description = "OIDC issuer URL (the token `iss` claim). Optional for github (default https://token.actions.githubusercontent.com). Required for gitlab, for example https://gitlab.com or your self-managed host."
  type        = string
  default     = null

  # When ci_platform is not valid, skip this check. The ci_platform check reports it.
  validation {
    condition     = var.issuer_url != null || try(local.platforms[var.ci_platform].default_issuer_url != null, true)
    error_message = "issuer_url is required for this ci_platform (it has no default issuer URL)."
  }

  validation {
    condition     = var.issuer_url == null || can(regex("^https://[^*\\s]+$", var.issuer_url))
    error_message = "issuer_url must start with https:// and have no spaces or wildcards."
  }
}

variable "repository" {
  description = "Repository path. GitHub: owner/repo. GitLab: group/project (subgroups allowed, like group/sub/project)."
  type        = string

  validation {
    condition     = can(regex(try(local.platforms[var.ci_platform].repository_pattern, ""), var.repository))
    error_message = "repository must be a full path with no wildcards: owner/repo for github, group[/subgroup]/project for gitlab."
  }
}

variable "repository_id" {
  description = "Numeric ID of the repository. GitHub: gh api repos/OWNER/REPO --jq .id. GitLab: the project ID (Settings > General). Stays the same when the repo is renamed."
  type        = string

  validation {
    condition     = can(regex("^[0-9]+$", var.repository_id))
    error_message = "repository_id must be the numeric repository (GitHub) or project (GitLab) ID."
  }
}

variable "owner_id" {
  description = "Numeric ID of the repository owner. GitHub: gh api repos/OWNER/REPO --jq .owner.id. GitLab: the namespace (group) ID of the project."
  type        = string

  validation {
    condition     = can(regex("^[0-9]+$", var.owner_id))
    error_message = "owner_id must be the numeric owner (GitHub) or namespace (GitLab) ID."
  }
}

variable "events" {
  description = "Pipeline events that may get a token. Null uses the platform default: github push, workflow_dispatch, schedule; gitlab push, web, schedule."
  type        = list(string)
  default     = null

  validation {
    condition     = var.events == null || (length(var.events) > 0 && alltrue([for e in coalesce(var.events, ["x"]) : can(regex("^[a-z_]+$", e))]))
    error_message = "events must be null or a non-empty list of event names (lowercase letters and underscores)."
  }
}

variable "branch" {
  description = "Branch the pipeline runs from. Only this branch can get a token. For gitlab it must also be a protected branch."
  type        = string
  default     = "main"

  validation {
    condition     = can(regex("^[^*\\s]+$", var.branch))
    error_message = "branch must be one exact branch name: not empty, no spaces, no wildcards."
  }
}

variable "workspace_id" {
  description = "Tagged ID (wrkspc_...) of the workspace the pipeline works in. Tokens are scoped to this workspace."
  type        = string

  validation {
    condition     = can(regex("^wrkspc_[A-Za-z0-9]+$", var.workspace_id))
    error_message = "workspace_id must be a workspace ID like wrkspc_...."
  }
}

variable "service_account_name" {
  description = "Name of the service account the pipeline acts as. Also the base name of the issuer and rule. Lowercase letters, digits and hyphens."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]{1,248}$", var.service_account_name))
    error_message = "service_account_name must use only lowercase letters, digits and hyphens, 1 to 248 characters."
  }
}

variable "audience" {
  description = "Exact `aud` the pipeline puts in its OIDC token, for example https://api.anthropic.com. Null leaves Anthropic's default audience check for the issuer."
  type        = string
  default     = null

  validation {
    condition     = var.audience == null || can(regex("^[^*\\s]+$", var.audience))
    error_message = "audience must be null or one exact value with no spaces or wildcards."
  }
}
