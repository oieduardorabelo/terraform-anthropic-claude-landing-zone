# Bootstrap: give CI an org-admin login (once per org)

Terraform manages workspaces, members, spend limits and org settings. For that, the pipeline needs an `org:admin` token. Anthropic does **not** let Terraform (or any OAuth or federated caller) create an `org:admin` federation rule. A person makes it once in the Claude Console. After that, CI logs in with its own OIDC token, and no API key is stored anywhere.

Source: [Bootstrap a workload to manage WIF](https://platform.claude.com/docs/en/manage-claude/wif-admin-api#bootstrap-a-workload-to-manage-wif), [Permissions and constraints](https://platform.claude.com/docs/en/manage-claude/wif-admin-api#permissions-and-constraints).

Keep these three objects **out of Terraform**. Terraform can't update them later.

## How the pipeline uses it

| Event | What runs | Org login |
|---|---|---|
| Merge request / pull request | `scripts/check.sh` (offline: generated code, fmt, tests) | none |
| Push to protected `main` | checks, then `plan` for every stack, plan saved | yes |
| A person reads the plan and starts `apply` | applies that exact saved plan | yes |
| Daily schedule on `main` | `plan -detailed-exitcode`: fails if the org drifted | yes |

The org-admin rule matches **only** the protected `main` branch, so code on any other branch can never get org-admin. Review happens in the merge request (code) and before `apply` (plan).

## Who

An org admin of the customer's Claude Platform org, with a Maintainer of the GitLab project (or an admin of the GitHub repo).

## Steps

0. **Create the customer repo from this repo.** Copy the files, not the history:
   ```sh
   git clone --depth 1 https://github.com/oieduardorabelo/terraform-anthropic-claude-platform-landing-zone.git starter
   git -C starter archive --format=tar HEAD | tar -x -C <new-repo>
   ```
   Then, in the new repo:
   - Keep one pipeline: delete `.gitlab-ci.yml` (GitHub) or `.github/` (GitLab).
   - Move the example `live/acme` to `live/<customer>` (step 6).
   - Delete `LICENSE` or keep it, your choice (MIT).
1. **Repo ready.**
   - `main` is protected. Only Maintainers can merge (GitLab-managed state needs the Maintainer role of the user who starts the job).
   - GitLab: a protected environment `claude-org` with required approval (Operate > Environments).
   - GitHub: environments `claude-org-plan` (deployment branch: `main`) and `claude-org` (deployment branch: `main`, required reviewers). State credentials: see step 6.
   - **GitHub plan:** on a private repo, required reviewers and branch protection need a paid plan (Team or Enterprise for an org, Pro for a personal account). Without them, anyone with write access can push to `main`, and `apply` runs with no person in between. Don't create the org-admin rule on a repo without both.
   - Until step 5 is done, the pipelines run only the offline checks. The org jobs skip themselves when `ANTHROPIC_FEDERATION_RULE_ID` is not set.
2. **Console: add the issuer.**
   - GitLab: issuer URL = your GitLab base URL, exactly as in the token `iss` claim (for example `https://gitlab.example.com`).
   - GitHub: `https://token.actions.githubusercontent.com`.
   - Name it `terraform-org-admin-issuer`.
   - Keep the max token lifetime at the default 1 hour. The GitLab login jobs use `timeout: 55m` because a GitLab token lives as long as the job timeout.
3. **Console: add a service account** `terraform-org-admin`, org role `admin`.
4. **Console: add a federation rule** `terraform-org-admin-rule`:
   - Scope: `org:admin`. Target: the `terraform-org-admin` service account.
   - Workspace: the org **default** workspace (an org:admin federation token can manage org webhooks only from the default workspace).
   - Audience: `https://api.anthropic.com` (the same as `global.anthropic_oidc_audience` and both pipelines; `scripts/check.sh` checks they match).
   - Match, GitLab (all required):
     - `project_id = <numeric id>` (an ID, so a renamed or re-created project can't reuse the rule)
     - `ref = main`, `ref_type = branch`, `ref_protected = "true"`
     - `ci_config_ref_uri = <host>/<group>/<project>//.gitlab-ci.yml@refs/heads/main`
   - Match, GitHub (all required):
     - `repository_id = <numeric id>`, `repository_owner_id = <numeric id>`
     - `ref = refs/heads/main`
     - `job_workflow_ref = <owner>/<repo>/.github/workflows/claude-org.yml@refs/heads/main`
     - environment: one of `claude-org-plan`, `claude-org`. `claims` matches one exact value, so use a CEL `condition` such as `claims.environment in ["claude-org-plan", "claude-org"]`.
     - This blocks other workflows and events on `main` (for example `pull_request_target` or `workflow_run`, which run with `ref = main` but can run PR code).
5. **CI variables** (IDs, not secrets):
   - `ANTHROPIC_ORGANIZATION_ID`
   - `ANTHROPIC_FEDERATION_RULE_ID` (`fdrl_...`)
   - `ANTHROPIC_SERVICE_ACCOUNT_ID` (`svac_...`)
   - GitLab: protected variables, so only `main` sees them. GitHub: repo variables are fine. They are only IDs, and the rule match is what protects the org.
6. **Repo config.** **Move** (don't copy) `live/acme` to `live/<customer>`. Then, in the moved stack:
   - set a new stack `id` (`uuidgen | tr A-Z a-z`) and a new stack `name` in `org/stack.tm.hcl`. The name is part of the state address, so two stacks with one name would share state. `scripts/check.sh` fails on duplicate ids or names.
   - set `anthropic_organization_id`, the CI values and the state location in `live/<customer>/config.tm.hcl`. `state_backend` is `gitlab` (GitLab-managed state) or `s3` (an S3 bucket; Terramate stops with an error on any other value). For `s3` on GitHub, set the `AWS_STATE_ROLE_ARN` and `AWS_REGION` repo variables; the workflow logs in to AWS with GitHub OIDC.
   - run `terramate generate` and commit, together with `org/.terraform.lock.hcl`.
7. **Start state.**
   - New org: write `workspaces.yaml` by hand.
   - Existing org: run `scripts/import-existing` (see its README) to write `workspaces.yaml` and `imports.tf`.
8. **First run.** Merge to `main`, read the plan in the `plan` job, then start `apply`. For an existing org, the plan shows the imports **and** what the starter adds:
   - compliance settings (`compliance_api` in the stack),
   - a pipeline identity for each workspace with a `ci:` block,
   - spend limits from `modules/policy/policy.json`. A limit for the same scope and period that already exists is taken over, and its amount changes to the policy value.

## Check it worked

- The `plan` job on `main` logs in (`anthropic-login: wrote profile 'ci'`) and plans.
- A job on another branch can't log in: the rule doesn't match. Try it once with a throwaway branch and a manual job that runs `scripts/ci/anthropic-login.sh` and `terraform plan`. It must fail at the token exchange.

## Changing things later

- Renaming a workspace key in `workspaces.yaml`, or a service account name, is destroy and create of protected resources (`deletion_protection = true`). Use a `moved` block instead.
- RBAC groups are not managed here: the provider needs an Enterprise Admin API key with the RBAC scopes, and this pipeline logs in with an org:admin federation token.

## Open items to confirm on the first real org

- GitLab `ref_protected` claim type. GitLab shows it as the string `"true"`. If a real token has a boolean, the rule needs a CEL `condition` instead of `claims`.
- Whether `compliance_settings` needs a particular plan or credential.
