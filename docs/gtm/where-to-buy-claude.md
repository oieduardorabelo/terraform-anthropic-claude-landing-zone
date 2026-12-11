# Where to buy Claude

The same Claude models are available direct from Anthropic, inside the big clouds, and through AI gateways. The right place depends on two questions: who will use Claude, people or software, and how the company likes to buy and control its tools.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="../diagrams/where-to-buy-dark.svg">
  <img alt="Who uses Claude? People go to claude.ai Team or Enterprise. Developers use Claude Code with a claude.ai seat, a Platform org key, or Bedrock or Vertex. For software: a cloud commitment or data rules point to Bedrock, Vertex or Foundry, the newest features point to the Claude Platform org, and many model providers point to a gateway." src="../diagrams/where-to-buy.svg">
</picture>

## Three ways to get Claude

**Direct from Anthropic.** People use claude.ai Team or Enterprise, and software uses a Claude Platform org with the API. You get new models and features first, and Anthropic supports you directly. It is one more vendor and one more bill for procurement.

**Inside a cloud.** Amazon Bedrock, Google Vertex AI and Microsoft Foundry offer Claude models through their own APIs. You buy with your existing cloud account, use the same identity, network and regions you already have, and the spend can count against your cloud commitment. Some features arrive later or not at all, and the quotas are controlled by the cloud. There is no chat app for people here, only the model.

**Through a gateway.** Vercel AI Gateway, Databricks and similar tools put many model providers behind one API. You get one bill, one place to watch usage, and an automatic switch to another model when one fails. It adds one more service in the middle, maybe a price markup, and Claude-specific features can be missing or late.

## How each offering fits

claude.ai Team and Enterprise are for people, and the clouds and gateways don't have a chat app to replace them. So for people, claude.ai is still the answer, no matter which cloud the company uses.

Claude Code is in the middle. Developers can use it with a claude.ai seat, with API keys from a Platform org, or with Bedrock or Vertex behind it. This last option helps teams that have a cloud budget but can't buy new seats.

For software, the Claude Platform org competes directly with the clouds and gateways, and this is where the real choice is.

## Patterns that work

**People on claude.ai, software on the cloud.** Enterprise for the staff and Bedrock or Vertex for production apps, paid with the cloud commitment. This is very common in big companies.

**Build direct, run on the cloud.** Developers try new features on the Platform org and production runs on the cloud because of procurement and data rules. Before you promise a feature, check it exists on the cloud too.

**Gateway only for real multi-model use.** If the customer really uses more than one model provider, a gateway makes sense. If they only use Claude, it mostly adds a hop and loses features.

**Claude Code on the cloud.** For developer teams that have cloud budget but no approval for claude.ai seats.

## Simple rule

People use claude.ai. Software with a cloud commitment or strict data rules goes to Bedrock, Vertex or Foundry. Software that needs the newest features goes to the Claude Platform org. Many model providers at the same time means a gateway.

## Things to remember

Each path has its own admin. The Platform org has its own members and keys, the clouds use their own IAM, and gateways have their own accounts and keys. claude.ai SSO and policies don't reach any of them, so name an owner for each path the company uses.

## Questions for the customer

1. Who will use Claude, people, software or both?
2. Do you have a commitment with AWS, Google or Microsoft you want to use?
3. Does security need a specific network, region or identity setup?
4. Do you need the newest Claude features, or are stable features enough?
5. Do you use, or plan to use, models from other providers too?
