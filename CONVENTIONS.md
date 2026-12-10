# Conventions (read before changing anything)

Rules every module, script and test in this folder follows. Agents and people both.

## Source of truth

- Provider `anthropics/anthropic` pinned to `= 0.1.0`. Terraform `>= 1.11` (write-only arguments).
- `schema/anthropic-0.1.0.json` is the provider schema (`terraform providers schema -json`). Check every resource argument name and type against it. Do not guess from blog posts.
- Read it with jq, for example:
  `jq '.provider_schemas["registry.terraform.io/anthropics/anthropic"].resource_schemas.anthropic_workspace.block' schema/anthropic-0.1.0.json`

## Coding rules

1. One state set is one state type. Use a string variable with a `validation` block listing the allowed values. No groups of booleans for one state.
2. Derive per-state data from one lookup table in `locals` keyed by that state. No chains of conditionals for that data.
3. A rule enforced in two places lives once (for example in a shared `locals` or a `variable` validation), and both places read it.
4. A fixed value is enforced (validation), not only defaulted.
5. No inputs or outputs that nothing uses yet.
6. One name per thing. Names in modules match provider names (`workspace_role`, not `role`).
7. Secrets only through write-only arguments (`*_wo` with `*_wo_version`). Never as plain variables that land in state. Mark secret variables `sensitive = true` and `ephemeral = true` where allowed.
8. Keep `deletion_protection` at the provider default (`true`). Don't expose a switch for it in v1.

## Module layout

```
modules/<name>/
  versions.tf    # required_providers block, same pin as above; no provider block
  variables.tf
  main.tf
  outputs.tf
  README.md      # purpose, inputs, outputs, one example; short and plain English
  tests/*.tftest.hcl
```

## Gates (all must pass before a unit is done)

Whole repo: `./scripts/check.sh` (the same script CI runs). Per module:

From the module folder:

```
terraform fmt -check -recursive
terraform init -backend=false -input=false
terraform validate
terraform test
```

Tests use `mock_provider "anthropic" {}` so they run offline with no credentials. Cover: the happy path plans, and every validation rejects bad input (`expect_failures`).

## Style

Plain, short English in docs and descriptions. Simple words; the readers are often not native English speakers.
