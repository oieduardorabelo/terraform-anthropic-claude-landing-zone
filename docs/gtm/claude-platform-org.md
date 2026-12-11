# Claude Platform org

Claude for software. Your apps, agents and pipelines call Claude through the API and you pay per token.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="../diagrams/org-types-dark.svg">
  <img alt="claude.ai Team moves up to claude.ai Enterprise when the rollout goes company-wide. From Team or Enterprise you add a Claude Platform org, not replace, when you build on the API. Most companies use both: claude.ai for people and a Platform org for builders." src="../diagrams/org-types.svg">
</picture>

## What it is

This is the developer side of Anthropic, and you manage it in the Claude Console at [platform.claude.com](https://platform.claude.com). Your code calls Claude with the API. The org has workspaces to separate teams and projects, API keys, usage and cost reports, and a full Admin API so you can manage everything from code.

## Who it is for

Product teams putting Claude inside their own app, teams building agents, internal tools and data pipelines, and CI jobs that use Claude for code review, tests or docs. It also works for developers who prefer to pay Claude Code by usage instead of by seat.

## Good points

You pay only for what you use, with no seats, so it is cheap to start and the cost grows with the real usage. You get all the models and all the API features, like tools, files, batches and prompt caching. Workspaces keep keys, members, limits and cost separated per team or project. The full Admin API makes it a good fit for infrastructure as code, and CI can log in with short-lived OIDC tokens instead of saved keys. Anthropic does not train models on API data by default.

## Bad points

The cost changes every month, and a bug or a busy month can make the bill go up, so you need limits and alerts. There is no ready chat app for end users, someone needs to write and run the code. New orgs start with low rate limits that go up with spend and history, or after a talk with Anthropic. And the governance is your job, without clear rules the keys and workspaces grow by hand and soon nobody knows who owns what.

## What it can't do

It does not replace claude.ai. People who just want to chat or work with documents need Team or Enterprise. Some org features like workspace spend limits, webhooks and customer-managed keys can need Anthropic to turn them on for your org. Also the claude.ai SSO and policies don't apply here, this org has its own members and admins.

## Choose a Platform org when

The user is software, like an app, an agent, a pipeline or a CI job, you want to pay by usage with full control over models and features, or you need to split cost and access by team or project.

## Don't choose it when

The need is only people using Claude for daily work. Team or Enterprise fit better there and the cost is easier to plan.

## When to grow it

When more teams start building, create one workspace per team and environment, like sandbox, dev and prod. When spend goes up, set limits, follow the usage reports and talk with Anthropic about rate limits and commitments. When many people change things in the org, manage it as code with reviews and take the saved keys out of CI.

## When to add claude.ai

Add it when people who don't build software also want Claude for daily work, Team for a small group and Enterprise for the whole company. Many companies use both, claude.ai for people and a Platform org for builders, with two orgs and two bills.

## Questions for the customer

1. What will call Claude, which apps, agents or pipelines?
2. Which teams are building, and do they need separate cost and access?
3. How much usage do you expect, and are the current rate limits enough?
4. How will you control keys and spend, and who owns the org?
