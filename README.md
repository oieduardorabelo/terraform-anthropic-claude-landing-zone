# Claude Landing Zone

> **Example repo.** A simulated customer, "Acme", set up from the starter by following [docs/bootstrap.md](docs/bootstrap.md). Every organization, user, service account, bucket and repository ID here is fake. Nothing here has been applied to a real Claude organization. See [PR #1](../../pull/1) for a change the guardrails block.

**Your Claude organization as code.** A landing zone for Anthropic Claude, like an AWS landing zone for your Claude org: Terraform + Terramate for workspaces, members, spend limits, telemetry and keyless OIDC CI (GitHub Actions / GitLab CI), with guardrails, drift detection and reviewed applies.

Manage an Anthropic (Claude) organization with Terraform: workspaces, members, service accounts, spend limits, org settings, and pipeline logins without stored keys. Built on the official provider [`anthropics/anthropic`](https://registry.terraform.io/providers/anthropics/anthropic/0.1.0/docs) (public beta) and the [Terramate CLI](https://terramate.io) for stacks.

## Status

- Provider pinned to `= 0.1.0`. It's a beta, so upgrade on purpose.
- Everything that can run offline is tested: `./scripts/check.sh`.
- **Not yet run against a real org.** The first live run is still to do: plan, apply, destroy, and an import with zero diff.

## Layout

```
modules/
  policy/          policy.json: tiers, roles, spend scope per plan. The one source of rules.
  workspace/       one workspace + members + service accounts (+ spend limit when the plan allows)
  org-baseline/    compliance API, OpenTelemetry destination, org webhook, CMEK, per-user spend limits
  ci-federation/   a pipeline identity for one workspace (GitLab or GitHub OIDC, workspace:developer)
live/example/org/  a Terramate stack: workspaces.yaml + main.tf. Move it to live/<customer>.
terramate.tm.hcl   one source for the provider pin, backend (gitlab | s3), provider block and shared values
scripts/
  check.sh             the offline gate (same command locally and in CI)
  check_consistency.py values that CI files and Terramate must share
  ci/anthropic-login.sh  CI OIDC token -> Anthropic federation profile
  import-existing/     bring an existing org under Terraform
schema/            the provider schema (source of truth for argument names) and its lock file
docs/              bootstrap runbook
```

## How it works

```
workspaces.yaml --> policy (tier rules) --> workspace x N --> org-baseline
                                        \-> ci-federation (workspaces with a ci: block)
```

- **One setting per workspace: its `tier`** (`sandbox`, `dev`, `prod`). The tier decides the allowed member roles, the color, and the spend limit. The rules live in `modules/policy/policy.json`. Terraform and the import script both read that file.
- **Plan decides spend limits.** Enterprise orgs: per-user limits. Console orgs: none by default, because workspace limits through the API are early access. Set `console` to `workspace` in `policy.json` once Anthropic enables it for the org.
- **Pipelines** (`.gitlab-ci.yml`, `.github/workflows/claude-org.yml`):

| Event | Runs | Org login |
|---|---|---|
| Merge request / pull request | `scripts/check.sh` | no |
| Push to protected `main` | checks, plan every stack, save the plan | yes |
| Manual, after a person reads the plan | apply that exact plan | yes |
| Daily schedule | plan, fail on drift | yes |

- **Login without keys.** A person creates one `org:admin` federation rule in the Claude Console, once. Terraform can't create one. After that, CI exchanges its own OIDC token for a short-lived token. See [docs/bootstrap.md](docs/bootstrap.md).

## Start

1. Follow [docs/bootstrap.md](docs/bootstrap.md): the Console setup, the CI variables, and moving `live/example` to `live/<customer>`.
2. New org: edit `live/<customer>/org/workspaces.yaml`. Existing org: run [scripts/import-existing](scripts/import-existing/README.md).
3. Merge to `main`, read the plan, start the apply.

## Develop

Needs Terraform >= 1.11, Terramate 0.17, Python 3.10+. No Anthropic credentials.

```sh
./scripts/check.sh
```

Rules for changes: [CONVENTIONS.md](CONVENTIONS.md). Module docs: `modules/*/README.md`.

## Not covered (yet)

| Not covered | Why |
|---|---|
| SSO/SCIM setup, Claude Code managed settings, org invites | No provider resources. Config lifecycle is a separate build. |
| RBAC groups | They need an Enterprise Admin API key with RBAC scopes, and CI logs in with an org:admin federation token. |
| Managed Agents resources | They need a separate identity and a separate state (agent state holds prompts). Planned for later. |
| The `ci-federation` rule | It matches repo and branch names only. ID claims and event pinning come later. The org-admin rule in the bootstrap runbook already uses ID claims. |

## License

MIT. See [LICENSE](LICENSE).
