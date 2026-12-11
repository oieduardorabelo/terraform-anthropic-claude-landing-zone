# Claude Landing Zone

> **Example repo.** A simulated customer, "Acme", set up from the starter by following [docs/bootstrap.md](docs/bootstrap.md). Every organization, user, service account, bucket and repository ID here is fake. Nothing here has been applied to a real Claude organization. See [PR #1](../../pull/1) for a change the guardrails block.

**Your Claude organization as code.** A landing zone for Anthropic Claude, like an AWS landing zone for your Claude org: Terraform + Terramate for workspaces, members, spend limits, telemetry and keyless OIDC CI (GitHub Actions / GitLab CI), with guardrails, drift detection and reviewed applies.

Built on the official provider [`anthropics/anthropic`](https://registry.terraform.io/providers/anthropics/anthropic/0.1.0/docs) (public beta) and the [Terramate CLI](https://terramate.io) for stacks.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/diagrams/landing-zone-map-dark.svg">
  <img alt="AWS landing zone parts mapped to Claude Landing Zone parts: accounts to workspaces, SCPs to tier rules, IAM to members and OIDC, log archive to OpenTelemetry and Compliance API, KMS to customer-managed keys, drift detection to a daily drift plan" src="docs/diagrams/landing-zone-map.svg">
</picture>

## Status

- Provider pinned to `= 0.1.0` (public beta). Upgrade on purpose.
- Tested against a live Claude Console org: plan, apply, second plan with no changes, import, destroy.
- Not tested against a Claude Enterprise org (per-user spend limits).
- Offline checks: `./scripts/check.sh`.

## Credentials

- Terraform needs an `org:admin` login. On a laptop: `ant auth login --admin` (a person signs in once in the browser). In CI: the federation token (see [docs/bootstrap.md](docs/bootstrap.md)).
- An Admin API key is not enough. The API refuses it for service accounts and federation.

## Remove a stack

- Workspaces, service accounts, federation issuers and federation rules keep `deletion_protection = true`. `terraform destroy` fails until a reviewed change turns it off in the modules.
- Set `compliance_api = "disabled"` and apply before you remove `org-baseline`. Destroy alone leaves the Compliance API on.

## How it works

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/diagrams/how-it-works-dark.svg">
  <img alt="Your Git repo (workspaces.yaml, policy.json, terramate.tm.hcl) is planned by Terraform and Terramate modules (policy, workspace, ci-federation, org-baseline) and applied to the Claude organization (workspaces, members, spend limits, compliance, telemetry, webhooks, CMEK, keyless logins)" src="docs/diagrams/how-it-works.svg">
</picture>

- **One setting per workspace: its `tier`** (`sandbox`, `dev`, `prod`). The tier decides the allowed member roles, the color and the spend limit. The rules live in `modules/policy/policy.json`. Terraform and the import script both read that file.
- **Plan decides spend limits.** Enterprise orgs: per-user limits. Console orgs: none by default, because workspace limits through the API are early access. Set `console` to `workspace` in `policy.json` once Anthropic enables it for the org.

## Every change: reviewed twice, applied once

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/diagrams/pipeline-dark.svg">
  <img alt="Pipeline: edit workspaces.yaml, open a pull request, the offline check runs. A broken tier rule blocks the PR. Otherwise review and merge to main, plan every stack and save the plan, a person approves, CI applies that exact plan. CI logs in with its OIDC token through a federation rule, no stored keys. A daily plan fails on drift." src="docs/diagrams/pipeline.svg">
</picture>

| Event | Runs | Org login |
|---|---|---|
| Pull request | `scripts/check.sh` | no |
| Push to protected `main` | checks, plan every stack, save the plan | yes |
| Manual, after a person reads the plan | apply that exact plan | yes |
| Daily schedule | plan, fail on drift | yes |

- **Login without keys.** A person creates one `org:admin` federation rule in the Claude Console, once. Terraform can't create one. After that, CI exchanges its own OIDC token for a short-lived token. See [docs/bootstrap.md](docs/bootstrap.md).
- This repo uses GitHub Actions (`.github/workflows/claude-org.yml`). The starter also ships a GitLab CI pipeline with the same steps.

## Layout

```
modules/
  policy/          policy.json: tiers, roles, spend scope per plan. The one source of rules.
  workspace/       one workspace + members + service accounts (+ spend limit when the plan allows)
  org-baseline/    compliance API, OpenTelemetry destination, org webhook, CMEK, per-user spend limits
  ci-federation/   a pipeline identity for one workspace (GitHub or GitLab OIDC, workspace:developer)
live/acme/
  config.tm.hcl    Acme's choices: S3 state, GitHub CI
  org/             a Terramate stack: workspaces.yaml + main.tf + tests
terramate.tm.hcl   one source for the provider pin, backend (gitlab | s3), provider block and shared values
scripts/
  check.sh             the offline gate (same command locally and in CI)
  check_consistency.py values that CI files and Terramate must share
  ci/anthropic-login.sh  CI OIDC token -> Anthropic federation profile
  import-existing/     bring an existing org under Terraform
schema/            the provider schema (source of truth for argument names) and its lock file
docs/              bootstrap runbook, diagrams (.excalidraw sources + SVG)
```

## Start

1. Follow [docs/bootstrap.md](docs/bootstrap.md): the Console setup, the CI variables and your `live/<customer>` folder.
2. New org: edit `live/<customer>/org/workspaces.yaml`. Existing org: run [scripts/import-existing](scripts/import-existing/README.md).
3. Merge to `main`, read the plan, approve the apply.

## Develop

Needs Terraform >= 1.11, Terramate 0.17, Python 3.10+. No Anthropic credentials.

```sh
./scripts/check.sh
```

Rules for changes: [CONVENTIONS.md](CONVENTIONS.md). Module docs: `modules/*/README.md`.

Diagrams: open the `.excalidraw` files in [excalidraw.com](https://excalidraw.com) to edit. SVGs are rendered with the official [Excalidraw CLI](https://github.com/excalidraw/cli) (`excalidraw check`, then `excalidraw render --theme light|dark`).

## Not covered (yet)

| Not covered | Why |
|---|---|
| SSO/SCIM setup, Claude Code managed settings, org invites | No provider resources. Config lifecycle is a separate build. |
| RBAC groups | They need an Enterprise Admin API key with RBAC scopes, and CI logs in with an org:admin federation token. |
| Managed Agents resources | They need a separate identity and a separate state (agent state holds prompts). Planned for later. |
| The `ci-federation` rule | It matches repo and branch names only. ID claims and event pinning come later. The org-admin rule in the bootstrap runbook already uses ID claims. |

## License

MIT. See [LICENSE](LICENSE).
