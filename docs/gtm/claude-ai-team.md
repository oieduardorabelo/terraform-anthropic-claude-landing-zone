# claude.ai Team

Claude for a group of people, you pay per seat and can start in a few minutes.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="../diagrams/org-types-dark.svg">
  <img alt="claude.ai Team moves up to claude.ai Enterprise when the rollout goes company-wide. From Team or Enterprise you add a Claude Platform org, not replace, when you build on the API. Most companies use both: claude.ai for people and a Platform org for builders." src="../diagrams/org-types.svg">
</picture>

## What it is

Team is a shared claude.ai space for your team. Each person gets a seat with the Claude app and Claude Code, and one admin takes care of seats and billing. It is made for people, not for software, so there is no API behind it.

## Who it is for

A small or medium team that wants Claude for daily work like writing, research, analysis and coding. It is also a good first step for a department that wants to try Claude before a bigger rollout.

## Good points

You start fast, with a credit card and no contract. The cost is easy to plan because you pay a fixed price per seat. People can share projects and chats, and Anthropic does not train models on your data by default. The admin work is small, you invite people and remove them and that is it.

## Bad points

The admin controls are light compared with Enterprise, and the user management is mostly manual, so when people join or leave the company someone needs to remember to update the seats. There is no Admin API, so you can't automate anything from code. And you pay the full seat even for people who use Claude only a few times per month.

## What it can't do

Team is not for building products. If an app, an agent or a CI job needs to call Claude, you need a Claude Platform org. Things like audit logs, data retention rules and SSO/SCIM are Enterprise features.

## Choose Team when

The users are people, you want to start this week without a procurement process, and security has simple needs.

## Don't choose Team when

Security or legal needs SSO/SCIM, audit logs or a contract from the first day, then go straight to Enterprise. If the main need is software calling Claude, go to a Claude Platform org.

## When to move to Enterprise

Move when Claude goes to the whole company, when many teams start to ask for their own Team plan, when security asks for SSO/SCIM and audit logs, or when procurement asks for a contract.

## When to add a Claude Platform org

Add one when someone starts to build an app, agent, internal tool or CI job with Claude. You keep Team for people and use the Platform org for software, one does not replace the other.

## Questions for the customer

1. Who will use Claude, people, software or both?
2. How many people today, and in six months?
3. Does security need SSO/SCIM or audit logs now?
4. Do you need to follow a procurement or contract process?
