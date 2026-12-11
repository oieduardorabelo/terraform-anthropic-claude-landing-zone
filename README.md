# Claude Platform Landing Zone

> **Starter + example.** Copy this repo to start ([docs/bootstrap.md](docs/bootstrap.md)). `live/acme` is a made-up customer: all its IDs are fake. Replace it with your own. See [PR #1](../../pull/1) for a change the guardrails block.

**Your Claude Platform organization as code.** Like an AWS landing zone, for the Claude Platform. Manage workspaces, members, spend limits, telemetry and CI logins with Terraform + Terramate. Every change is reviewed. Nothing changes by hand.

Built on the official Terraform provider [`anthropics/anthropic`](https://registry.terraform.io/providers/anthropics/anthropic/0.1.0/docs) and the [Terramate CLI](https://terramate.io).

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/diagrams/landing-zone-map-dark.svg">
  <img alt="AWS landing zone parts mapped to Claude Platform Landing Zone parts: accounts to workspaces, SCPs to tier rules, IAM to members and OIDC, log archive to OpenTelemetry and Compliance API, KMS to customer-managed keys, drift detection to a daily drift plan" src="docs/diagrams/landing-zone-map.svg">
</picture>

## Which Claude organization?

Anthropic has two products, and each has its own organization. This repo manages the **Claude Platform** (Console) organization: the API side, where apps, agents, CI and API spend live.

| | Claude Platform org ([platform.claude.com](https://platform.claude.com)) | claude.ai Team | claude.ai Enterprise |
|---|---|---|---|
| Used for | the API: apps, agents, CI | Claude app and Claude Code for a team | Claude app and Claude Code for a company |
| Billing | pay per token | per seat | per seat, by contract |
| Workspaces | yes | no | no |
| Admin API | yes | no | yes, smaller set |
| **This repo** | **full support, tested** | **not supported** (no Admin API) | **partly** (members, per-user spend limits), not tested |

Many companies have both: claude.ai for their people, and a Claude Platform org for their builders. Use this repo for the Claude Platform org.

## Why use it

- **One file to read.** All workspaces and members live in `workspaces.yaml`. Git history is your audit log.
- **Guardrails, not good intentions.** Each workspace has a tier: `sandbox`, `dev` or `prod`. The tier sets the allowed roles, the color and the spend limit. A pull request that breaks a rule fails before review.
- **No stored keys in CI.** Pipelines log in with their own OIDC token (GitHub Actions or GitLab CI). Tokens are short-lived. Login rules match the repo by ID, not by name, and only for safe events.
- **Safe applies.** A person reads the plan. CI applies that exact plan, nothing else.
- **Drift is caught.** A daily plan fails if someone changed the org by hand.
- **Hard to delete by mistake.** Workspaces, service accounts and federation rules have deletion protection on.
- **Bring your existing org.** The import script reads your org and writes the config. The first plan imports it and changes nothing that exists.

## Tested

Live tests ran against a real Claude Platform org. Offline tests run on every pull request.

| Feature | Live | Result |
|---|---|---|
| Workspaces | yes | create, update, re-plan with no changes, import, destroy |
| Workspace members | yes | add, change role, re-plan with no changes, import, remove |
| CI login identities (`ci-federation`) | yes | create, re-plan with no changes, import, destroy |
| Compliance API | yes | enable, disable |
| OpenTelemetry export | yes | create, update, write-only auth header (never in state), destroy |
| Workspace spend limits | blocked | the API returns 403 until Anthropic enables it for the org |
| Org webhook | blocked | the API returns 404 until Anthropic enables it for the org |
| CMEK (customer-managed key) | blocked | the API returns 404 until Anthropic enables it for the org |
| Per-user spend limits | not yet | needs a Claude Enterprise org |

Offline, every module and stack has `terraform test` with a mock provider, plus `bun test` and a strict TypeScript check for the import and consistency scripts. Both CI pipelines are linted.

Provider is pinned to `= 0.1.0` (public beta). Upgrade on purpose.

## How it works

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/diagrams/how-it-works-dark.svg">
  <img alt="Your Git repo (workspaces.yaml, policy.json, terramate.tm.hcl) is planned by Terraform and Terramate modules (policy, workspace, ci-federation, org-baseline) and applied to the Claude Platform organization (workspaces, members, spend limits, compliance, telemetry, webhooks, CMEK, keyless logins)" src="docs/diagrams/how-it-works.svg">
</picture>

- Tier rules live in one file: `modules/policy/policy.json`. Terraform and the import script both read it.
- Spend limits depend on the org type. Enterprise: per-user limits. Console: none by default, because workspace limits in the API are early access. Set `console` to `workspace` in `policy.json` when Anthropic turns it on for your org.

## Every change: reviewed twice, applied once

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/diagrams/pipeline-dark.svg">
  <img alt="Pipeline: edit workspaces.yaml, open a pull request, the offline check runs. A broken tier rule blocks the PR. Otherwise review and merge to main, plan every stack and save the plan, a person approves, CI applies that exact plan. CI logs in with its OIDC token through a federation rule, no stored keys. A daily plan fails on drift." src="docs/diagrams/pipeline.svg">
</picture>

| When | What runs | Logs in to the org |
|---|---|---|
| Pull request | `scripts/check.sh` | no |
| Merge to `main` | checks, plan every stack, save the plan | yes |
| A person approves the plan | apply that exact plan | yes |
| Every day | plan, fail on drift | yes |

Both pipelines are included, with the same steps: GitHub Actions (`.github/workflows/claude-org.yml`) and GitLab CI (`.gitlab-ci.yml`). Keep the one you use.

## Credentials

- Terraform needs an `org:admin` login.
  - Laptop: `ant auth login --admin`. A person signs in once in the browser.
  - CI: the federation token. A person creates one `org:admin` federation rule in the Claude Console, once. See [docs/bootstrap.md](docs/bootstrap.md).
- An Admin API key is not enough. The API refuses it for service accounts and federation.

## Start

1. Follow [docs/bootstrap.md](docs/bootstrap.md): Console setup, CI variables and your `live/<customer>` folder.
2. New org: edit `live/<customer>/org/workspaces.yaml`. Existing org: run [scripts/import-existing](scripts/import-existing/README.md).
3. Merge to `main`, read the plan, approve the apply.

## Layout

```
modules/
  policy/          policy.json: tiers, roles, spend limits per org type. The one source of rules.
  workspace/       one workspace + members + service accounts (+ spend limit when allowed)
  org-baseline/    Compliance API, OpenTelemetry, org webhook, CMEK, per-user spend limits
  ci-federation/   a CI identity for one workspace (GitHub or GitLab OIDC)
live/acme/
  config.tm.hcl    Acme's choices: S3 state, GitHub CI
  org/             a Terramate stack: workspaces.yaml + main.tf + tests
terramate.tm.hcl   provider version, state backend (gitlab | s3) and shared values, in one place
scripts/
  check.sh               offline checks (same command on your laptop and in CI)
  check-consistency.ts   values that CI files and Terramate must share
  tests/one-ci-file.sh   check.sh must pass with only one of the two CI files (runs in GitHub CI)
  ci/anthropic-login.sh  CI OIDC token -> Anthropic login
  import-existing/       bring an existing org under Terraform
schema/            provider schema (the source for argument names) and lock file
tsconfig.json      strict type check for scripts/ (scripts/types/bun.d.ts: the Bun APIs used, no packages)
docs/              bootstrap runbook, diagrams (.excalidraw + SVG)
.github/workflows/ GitHub Actions pipeline
.gitlab-ci.yml     GitLab CI pipeline
```

## Remove a stack

- Deletion protection is on, so `terraform destroy` fails. Turn it off in the modules in a reviewed change first.
- Set `compliance_api = "disabled"` and apply before you remove `org-baseline`. Destroy alone leaves the Compliance API on.

## Develop

Needs Terraform >= 1.11, Terramate 0.17, Bun >= 1.2, [betterleaks](https://github.com/betterleaks/betterleaks) (secret scan of every commit). No packages to install: TypeScript for the type check comes from `bun x`, at the version pinned in CI. No Anthropic credentials.

```sh
./scripts/check.sh
```

Rules for changes: [CONVENTIONS.md](CONVENTIONS.md). Module docs: `modules/*/README.md`.

Diagrams: edit the `.excalidraw` files in [excalidraw.com](https://excalidraw.com). Render with the [Excalidraw CLI](https://github.com/excalidraw/cli): `excalidraw check`, then `excalidraw render --theme light|dark`.

## Not covered

| Not covered | Why |
|---|---|
| SSO/SCIM, Claude Code managed settings, org invites | The provider has no resources for them. |
| RBAC groups | They need an Enterprise Admin API key with RBAC scopes. CI logs in with an `org:admin` federation token. |
| Managed Agents | They need their own identity and their own state (agent state holds prompts). |

## License

MIT. See [LICENSE](LICENSE).
