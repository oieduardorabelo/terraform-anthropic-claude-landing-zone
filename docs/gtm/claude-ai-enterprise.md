# claude.ai Enterprise

Claude for the whole company, with the identity, security and contract controls a big organization needs.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="../diagrams/org-types-dark.svg">
  <img alt="claude.ai Team moves up to claude.ai Enterprise when the rollout goes company-wide. From Team or Enterprise you add a Claude Platform org, not replace, when you build on the API. Most companies use both: claude.ai for people and a Platform org for builders." src="../diagrams/org-types.svg">
</picture>

## What it is

Enterprise is claude.ai for many people across the company, with the Claude app and Claude Code, paid per seat under a contract. On top of what Team has, it gives the controls that IT, security and legal usually ask for, like SSO/SCIM, central admin, audit and compliance tools, and an Admin API for some tasks. Same as Team, it is made for people and not for software.

## Who it is for

Companies taking Claude to many teams or to everyone, companies in regulated areas like finance, health and government, and companies that already have more than one Team plan and want to bring them together.

## Good points

People join and leave through your identity provider with SSO and SCIM, so there is no manual work. You control roles and settings for the whole company in one place, security gets audit logs and data retention controls, and procurement gets a real contract with invoices and support from Anthropic. There is also an Admin API for some tasks like members and spend limits per user, and Anthropic does not train models on your data by default.

## Bad points

It takes more time to start because there is a sales process, a contract and normally a security review. You usually commit to a minimum number of seats for a year, and you still pay the full seat for people who use Claude only a little. The Admin API is smaller than the one in the Claude Platform org, so some settings stay in the admin console.

## What it can't do

Enterprise is not for building products. Apps, agents and CI jobs that call Claude need a Claude Platform org, which is a separate org with its own members, keys and bill. The Enterprise controls like SSO and policies don't apply to that org, so it needs its own rules.

## Choose Enterprise when

Many people will use Claude, security needs SSO/SCIM, audit logs or retention controls, procurement needs a contract, or you want one place to control how Claude is used in the company.

## Don't choose Enterprise when

It is only one small team testing Claude, then start with Team and move later. If the need is only software calling Claude, a Claude Platform org is enough.

## When to add a Claude Platform org

Add one when teams start to build apps, agents, internal tools or CI jobs with Claude, or when you want to pay for automation by usage and see the cost per team. For big companies this is the normal final setup, Enterprise for people and a Platform org for builders. These are two orgs with two bills and two groups of admins, so it is good to name one owner for each and agree how teams ask for API access.

## Questions for the customer

1. How many people will use Claude, and in how many teams?
2. Which identity provider do you use, and do you need SCIM?
3. What do security and legal need, like audit logs, retention or special terms?
4. Are teams also building with the API, and who owns that org?
