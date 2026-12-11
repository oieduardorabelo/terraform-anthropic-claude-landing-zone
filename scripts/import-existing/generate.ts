// Turn org.json (from discover/ + fetch-memberships.ts) into workspaces.yaml and imports.tf.
//
// Usage:
//   bun generate.ts org.json --org-plan console --out-dir out/ [--default-tier dev] [--policy PATH]
//
// Bun only, no packages. Exit 0 = files written (warnings may be printed to stderr).
// Exit 2 = bad input; nothing written.

const ROOT = `${import.meta.dir}/../..`;
export const DEFAULT_POLICY = `${ROOT}/modules/policy/policy.json`;
// Claim names, default events and fixed values of modules/ci-federation (one source).
export const CI_FACTS = `${ROOT}/modules/ci-federation/platforms.json`;
// Names the root stack gives a workspace's pipeline identity: "<key>-ci" in
// live/*/org/main.tf, plus "-issuer" / "-rule" in modules/ci-federation.
const ciNames = (key: string) => ({
  serviceAccount: `${key}-ci`,
  issuer: `${key}-ci-issuer`,
  rule: `${key}-ci-rule`,
});
const CONDITION_RE = /^claims\.([a-z_]+) in (\[.*\])$/;
// Org roles that already hold a role in every workspace. The API rejects
// adding or removing them as workspace members, so they are not imported.
// Values from the `role` attribute of the anthropic_organization_users data source.
const ORG_ROLES_IN_EVERY_WORKSPACE: ReadonlySet<string> = new Set(["admin", "billing"]);
const ID_RE = /^[A-Za-z0-9_-]+$/;
const PLAIN_YAML_RE = /^[A-Za-z][A-Za-z0-9_-]*$/;
const YAML_RESERVED: ReadonlySet<string> = new Set(["true", "false", "null", "yes", "no", "on", "off", "y", "n", "~"]);
const workspaceModule = (key: string) => `module.workspace["${key}"]`;
const ciModule = (key: string) => `module.workspace_ci["${key}"]`;

/** Bad input. Message is shown to the person; exit code 2. */
export class InputError extends Error {}

// One table: warning kind -> header text. Key order is the print order.
export const WARN_HEADERS = {
  color_change: "display_color matches no tier; using --default-tier. First plan will change the color:",
  tags_change: "existing `tier` tag differs from the picked tier. First plan will change it:",
  role_not_allowed: "member role not allowed by the tier. Plan will FAIL validation; pick another tier or role:",
  key_renamed: "two workspace names give the same key; added a number suffix:",
  skipped_default: "org default workspace skipped (not managed by Terraform):",
  skipped_org_role:
    "member skipped: org admins and billing members hold a role in every workspace (the API rejects managing them):",
  ci_not_matched:
    "service account is the target of a federation rule that is not a ci-federation identity. " +
    "Kept as a workspace service account; the rule, issuer and service account stay out of Terraform:",
} as const;
export type Warn = keyof typeof WARN_HEADERS;
const WARN_ORDER = Object.keys(WARN_HEADERS) as Warn[];

export type Policy = {
  colors: Map<string, string>; // tier -> lowercase color
  allowedRoles: Map<string, ReadonlySet<string>>; // tier -> roles
  orgPlans: string[];
  workspaceRoles: readonly string[]; // every provider workspace_role
};

/** A pipeline identity made by modules/ci-federation. */
export type Ci = {
  repository: string;
  repositoryId: string;
  ownerId: string;
  branch: string;
  events: string[] | null; // null = platform default
  serviceAccountId: string;
  issuerId: string;
  ruleId: string;
};

export type Workspace = {
  key: string;
  id: string;
  name: string;
  tier: string;
  members: Map<string, string>;
  serviceAccounts: Map<string, string>;
  tags: Map<string, string>;
  ci: Ci | null;
};

export class Result {
  workspaces: Workspace[] = [];
  warnings = new Map<Warn, string[]>();

  warn(kind: Warn, line: string): void {
    const list = this.warnings.get(kind) ?? [];
    list.push(line);
    this.warnings.set(kind, list);
  }
}

type PlatformFacts = {
  default_issuer_url: string | null;
  repository_claim: string;
  repository_id_claim: string;
  owner_id_claim: string;
  ref_prefix: string;
  event_claim: string;
  default_events: string[];
  extra_claims: Record<string, string>;
};
export type CiFacts = {
  fixed: { oauth_scope: string; organization_role: string; workspace_role: string };
  platforms: Record<string, PlatformFacts>;
};

// ---- small JSON helpers: org.json is input from outside, so read it as unknown.

type Obj = Record<string, unknown>;
const isObj = (v: unknown): v is Obj => typeof v === "object" && v !== null && !Array.isArray(v);
const obj = (v: unknown): Obj => (isObj(v) ? v : {});
const str = (v: unknown): string | undefined => (typeof v === "string" ? v : undefined);
/** Python-like repr for messages: strings in single quotes. */
const repr = (v: unknown): string => (typeof v === "string" ? `'${v}'` : v === undefined ? "None" : JSON.stringify(v));
const sameList = (a: readonly unknown[], b: readonly unknown[]) =>
  a.length === b.length && a.every((x, i) => x === b[i]);
const sameSet = (a: Iterable<string>, b: Iterable<string>) => {
  const sa = new Set(a);
  const sb = new Set(b);
  return sa.size === sb.size && [...sa].every((x) => sb.has(x));
};
const byString = (a: string, b: string) => (a < b ? -1 : a > b ? 1 : 0);
const sortedKeys = (m: Map<string, unknown>) => [...m.keys()].sort(byString);

export async function loadJson(path: string, what: string): Promise<unknown> {
  const file = Bun.file(path);
  if (!(await file.exists())) throw new InputError(`${what} not found: ${path}`);
  const text = await file.text();
  try {
    return JSON.parse(text);
  } catch (e) {
    throw new InputError(`${what} is not valid JSON (${path}): ${(e as Error).message}`);
  }
}

export async function loadPolicy(path: string): Promise<Policy> {
  const raw = obj(await loadJson(path, "policy file"));
  const shape = new InputError(
    `policy file ${path} has wrong shape (need workspace_roles, tiers.<tier>.display_color, ` +
      "tiers.<tier>.allowed_workspace_roles, spend_scopes)",
  );
  if (!isObj(raw.tiers) || !isObj(raw.spend_scopes) || !Array.isArray(raw.workspace_roles)) throw shape;
  const colors = new Map<string, string>();
  const allowedRoles = new Map<string, ReadonlySet<string>>();
  for (const [tier, v] of Object.entries(raw.tiers)) {
    const t = obj(v);
    if (t.display_color === undefined || !Array.isArray(t.allowed_workspace_roles)) throw shape;
    colors.set(tier, String(t.display_color).toLowerCase());
    allowedRoles.set(tier, new Set(t.allowed_workspace_roles.map(String)));
  }
  const orgPlans = Object.keys(raw.spend_scopes).sort(byString);
  const workspaceRoles = raw.workspace_roles.map(String);
  if (colors.size === 0 || orgPlans.length === 0 || workspaceRoles.length === 0) {
    throw new InputError(`policy file ${path} has no tiers, no spend_scopes or no workspace_roles`);
  }
  return { colors, allowedRoles, orgPlans, workspaceRoles };
}

export function slug(name: string): string {
  let s = name.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "");
  if (!/^[a-z]/.test(s)) s = `ws-${s}`.replace(/-+$/, "");
  return s;
}

function checkId(value: unknown, what: string): string {
  if (typeof value !== "string" || !ID_RE.test(value)) {
    throw new InputError(`bad ${what}: ${repr(value)} (expected letters, digits, _ or -)`);
  }
  return value;
}

function checkRole(value: unknown, where: string, policy: Policy): string {
  if (typeof value !== "string" || !policy.workspaceRoles.includes(value)) {
    throw new InputError(`bad workspace_role ${repr(value)} at ${where}; allowed: ${policy.workspaceRoles.join(", ")}`);
  }
  return value;
}

type User = { email?: unknown; role?: unknown };

/** org.json 'users': user_id -> {email, role} (from discover/). */
function loadUsers(org: Obj): Map<string, User> {
  const users = org.users ?? {};
  if (!isObj(users) || !Object.values(users).every(isObj)) {
    throw new InputError("org.json 'users' must be an object of user_id -> {email, role}. Run discover/ again.");
  }
  return new Map(Object.entries(users as Record<string, User>));
}

/** Tier whose color matches, else null (caller uses default tier). */
function pickTier(color: string, policy: Policy): string | null {
  for (const [tier, tierColor] of policy.colors) if (tierColor === color.toLowerCase()) return tier;
  return null;
}

export async function loadCiFacts(path: string = CI_FACTS): Promise<CiFacts> {
  const raw = obj(await loadJson(path, "ci-federation platforms file"));
  if (!isObj(raw.fixed) || !isObj(raw.platforms)) {
    throw new InputError(`${path} has wrong shape (need fixed, platforms)`);
  }
  return { fixed: raw.fixed, platforms: raw.platforms } as CiFacts;
}

/** Ci when the rule is exactly what modules/ci-federation makes for `key`, else the reason. */
function matchCi(rule: Obj, key: string, wsId: string, org: Obj, facts: CiFacts): Ci | string {
  const names = ciNames(key);
  const sid = str(rule.service_account_id) ?? "";
  const issuer = obj(obj(org.federation_issuers)[str(rule.issuer_id) ?? ""]);
  const workspaceIds = Array.isArray(rule.workspace_ids) ? rule.workspace_ids : null;
  if (rule.oauth_scope !== facts.fixed.oauth_scope) return `scope ${rule.oauth_scope ?? "None"}`;
  if (rule.all_workspaces || !workspaceIds || !sameList(workspaceIds, [wsId])) return "not bound to this one workspace";
  if (obj(org.service_accounts)[sid] !== names.serviceAccount) {
    return `service account name is not ${names.serviceAccount}`;
  }
  if (issuer.name !== names.issuer || rule.name !== names.rule) {
    return `issuer/rule names are not ${names.issuer} / ${names.rule}`;
  }
  const claims = obj(rule.claims);
  for (const [platform, f] of Object.entries(facts.platforms)) {
    const ids = [f.repository_claim, f.repository_id_claim, f.owner_id_claim] as const;
    if (!sameSet(Object.keys(claims), [...ids, "ref", ...Object.keys(f.extra_claims)])) continue;
    if (Object.entries(f.extra_claims).some(([k, v]) => claims[k] !== v)) continue;
    if (f.default_issuer_url && issuer.issuer_url !== f.default_issuer_url) continue;
    const ref = String(claims.ref);
    if (!ref.startsWith(f.ref_prefix)) continue;
    const m = CONDITION_RE.exec(str(rule.condition) ?? "");
    if (!m || m[1] !== f.event_claim) return `${platform} rule without an event condition (made by an older version?)`;
    const events = JSON.parse(m[2] ?? "[]") as string[];
    return {
      repository: String(claims[ids[0]]),
      repositoryId: String(claims[ids[1]]),
      ownerId: String(claims[ids[2]]),
      branch: ref.slice(f.ref_prefix.length),
      events: sameList(events, f.default_events) ? null : events,
      serviceAccountId: sid,
      issuerId: String(rule.issuer_id),
      ruleId: String(rule.id),
    };
  }
  return "claims do not match a ci_platform (repo name, repo ID, owner ID, ref)";
}

/** Move pipeline identities from serviceAccounts to ws.ci. */
function attachCi(result: Result, org: Obj, facts: CiFacts): void {
  const rules = org.federation_rules ?? [];
  if (!Array.isArray(rules)) throw new InputError("org.json 'federation_rules' must be a list. Run discover/ again.");
  const sorted = rules.map(obj).sort((a, b) => byString(String(a.id), String(b.id)));
  for (const ws of result.workspaces) {
    for (const rule of sorted) {
      const sid = str(rule.service_account_id);
      const boundIds = Array.isArray(rule.workspace_ids) ? rule.workspace_ids : [];
      if (sid === undefined || !ws.serviceAccounts.has(sid) || !boundIds.includes(ws.id)) continue;
      const ci = matchCi(rule, ws.key, ws.id, org, facts);
      if (typeof ci !== "string" && ws.ci === null && ws.serviceAccounts.get(sid) === facts.fixed.workspace_role) {
        ws.ci = ci;
        ws.serviceAccounts.delete(sid);
      } else {
        const reason = typeof ci === "string" ? ci : "second identity";
        result.warn("ci_not_matched", `${ws.key}: ${sid} rule ${String(rule.id)} (${reason})`);
      }
    }
  }
}

export async function build(org: unknown, policy: Policy, defaultTier: string, facts?: CiFacts): Promise<Result> {
  if (!isObj(org) || !Array.isArray(org.workspaces)) {
    throw new InputError("org.json must be an object with a 'workspaces' list (output of discover/)");
  }
  const users = loadUsers(org);
  const result = new Result();
  const rawList: unknown[] = [...org.workspaces].sort((a, b) => {
    const [x, y] = [obj(a), obj(b)];
    return byString(String(x.name ?? ""), String(y.name ?? "")) || byString(String(x.id ?? ""), String(y.id ?? ""));
  });
  const usedKeys = new Set<string>();

  for (const [i, w] of rawList.entries()) {
    if (!isObj(w)) throw new InputError(`workspaces[${i}] is not an object`);
    const wsId = checkId(w.id, `workspace id at workspaces[${i}]`);
    const name = w.name;
    if (typeof name !== "string" || !name) throw new InputError(`workspace ${wsId} has no name`);
    if (w.is_default) {
      result.warn("skipped_default", `${name} (${wsId})`);
      continue;
    }
    if (!("members" in w) || !("service_accounts" in w)) {
      throw new InputError(
        `workspace ${wsId} has no members/service_accounts. Run fetch-memberships.ts on org.json first.`,
      );
    }

    const base = slug(name);
    let key = base;
    for (let n = 2; usedKeys.has(key); n++) key = `${base}-${n}`;
    usedKeys.add(key);
    if (key !== base) result.warn("key_renamed", `${name} (${wsId}) -> ${key}`);

    const color = str(w.display_color) ?? "";
    let tier = pickTier(color, policy);
    if (tier === null) {
      tier = defaultTier;
      result.warn("color_change", `${key}: ${color || "(none)"} -> ${policy.colors.get(tier)} (${tier})`);
    }

    // The module sets the `tier` tag itself; carry every other tag over so
    // the first plan shows no tag change.
    const tags = new Map(Object.entries(obj(w.tags)).map(([k, v]) => [k, String(v)]));
    const oldTier = tags.get("tier");
    tags.delete("tier");
    if (oldTier !== tier) result.warn("tags_change", `${key}: tier tag ${oldTier || "(none)"} -> ${tier}`);

    if (!Array.isArray(w.members) || !Array.isArray(w.service_accounts)) {
      throw new InputError(`workspace ${wsId}: members and service_accounts must be lists`);
    }
    const allowed = policy.allowedRoles.get(tier) ?? new Set<string>();
    const members = new Map<string, string>();
    for (const m of w.members) {
      if (!isObj(m)) throw new InputError(`workspace ${wsId}: member entry is not an object`);
      const uid = checkId(m.user_id, `user_id in workspace ${wsId}`);
      const orgRole = str(users.get(uid)?.role);
      if (orgRole !== undefined && ORG_ROLES_IN_EVERY_WORKSPACE.has(orgRole)) {
        // Checked before the role: these members may show workspace_billing.
        result.warn("skipped_org_role", `${key}: ${uid} (org role ${orgRole})`);
        continue;
      }
      const role = checkRole(m.workspace_role, `workspace ${wsId} member ${uid}`, policy);
      members.set(uid, role);
      if (!allowed.has(role)) result.warn("role_not_allowed", `${key} (${tier}): ${uid} has ${role}`);
    }

    const serviceAccounts = new Map<string, string>();
    for (const s of w.service_accounts) {
      if (!isObj(s)) throw new InputError(`workspace ${wsId}: service account entry is not an object`);
      // The API sends implicit: null (not false) for an explicit membership.
      if (s.implicit === true) continue; // implicit default-workspace membership; can't be managed
      const sid = checkId(s.service_account_id, `service_account_id in workspace ${wsId}`);
      serviceAccounts.set(sid, checkRole(s.workspace_role, `workspace ${wsId} service account ${sid}`, policy));
    }

    result.workspaces.push({ key, id: wsId, name, tier, members, serviceAccounts, tags, ci: null });
  }

  result.workspaces.sort((a, b) => byString(a.key, b.key));
  attachCi(result, org, facts ?? (await loadCiFacts()));
  return result;
}

/** JSON string, like Python json.dumps(ensure_ascii=False). Valid YAML. */
const quote = (s: string) => JSON.stringify(s);

/** YAML scalar: plain when safe, else JSON double-quoted (valid YAML). */
export function scalar(s: string): string {
  return PLAIN_YAML_RE.test(s) && !YAML_RESERVED.has(s.toLowerCase()) ? s : quote(s);
}

export function renderYaml(result: Result, orgPlan: string, labels: ReadonlyMap<string, string>): string {
  const lines = [
    "# Generated by scripts/import-existing/generate.ts. Review before use.",
    `org_plan: ${scalar(orgPlan)}`,
    result.workspaces.length ? "workspaces:" : "workspaces: {}",
  ];
  const block = (title: string, entries: Map<string, string>) => {
    if (entries.size === 0) {
      lines.push(`    ${title}: {}`);
      return;
    }
    lines.push(`    ${title}:`);
    for (const k of sortedKeys(entries)) {
      const label = labels.get(k);
      lines.push(`      ${scalar(k)}: ${entries.get(k)}${label === undefined ? "" : `  # ${label}`}`);
    }
  };
  for (const ws of result.workspaces) {
    lines.push(`  ${scalar(ws.key)}:`, `    name: ${quote(ws.name)}`, `    tier: ${ws.tier}`);
    block("members", ws.members);
    block("service_accounts", ws.serviceAccounts);
    if (ws.tags.size) {
      lines.push("    tags:");
      for (const k of sortedKeys(ws.tags)) lines.push(`      ${scalar(k)}: ${scalar(ws.tags.get(k) ?? "")}`);
    }
    if (ws.ci) {
      lines.push(
        "    ci:",
        `      repository: ${quote(ws.ci.repository)}`,
        `      repository_id: ${quote(ws.ci.repositoryId)}`,
        `      owner_id: ${quote(ws.ci.ownerId)}`,
        `      branch: ${quote(ws.ci.branch)}`,
      );
      if (ws.ci.events !== null) lines.push(`      events: [${ws.ci.events.map(quote).join(", ")}]`);
    }
  }
  return lines.join("\n") + "\n";
}

export function renderImports(result: Result): string {
  const blocks = ["# Generated by scripts/import-existing/generate.ts. Delete after the first apply.\n"];
  const imp = (to: string, id: string) => blocks.push(`import {\n  to = ${to}\n  id = "${id}"\n}\n`);
  for (const ws of result.workspaces) {
    const mod = workspaceModule(ws.key);
    imp(`${mod}.anthropic_workspace.this`, ws.id);
    for (const uid of sortedKeys(ws.members)) imp(`${mod}.anthropic_workspace_member.this["${uid}"]`, `${ws.id}/${uid}`);
    for (const sid of sortedKeys(ws.serviceAccounts)) {
      imp(`${mod}.anthropic_workspace_service_account.this["${sid}"]`, `${ws.id}/${sid}`);
    }
    if (ws.ci) {
      const ci = ciModule(ws.key);
      imp(`${ci}.anthropic_federation_issuer.this`, ws.ci.issuerId);
      imp(`${ci}.anthropic_service_account.this`, ws.ci.serviceAccountId);
      imp(`${ci}.anthropic_workspace_service_account.this`, `${ws.id}/${ws.ci.serviceAccountId}`);
      imp(`${ci}.anthropic_federation_rule.this`, ws.ci.ruleId);
    }
  }
  return blocks.join("\n");
}

export function renderWarnings(result: Result): string {
  const out: string[] = [];
  for (const kind of WARN_ORDER) {
    const lines = result.warnings.get(kind);
    if (!lines?.length) continue;
    out.push(`WARNING [${kind}] ${WARN_HEADERS[kind]}`, ...lines.map((l) => `  - ${l}`));
  }
  return out.join("\n");
}

type Args = { orgJson: string; orgPlan: string; outDir: string; defaultTier: string; policy: string };
const FLAGS = { "--org-plan": "orgPlan", "--out-dir": "outDir", "--default-tier": "defaultTier", "--policy": "policy" } as const;
const USAGE =
  "usage: generate.ts org.json --org-plan PLAN --out-dir DIR [--default-tier dev] [--policy modules/policy/policy.json]";

function parseArgs(argv: readonly string[]): Args {
  const got: Partial<Record<(typeof FLAGS)[keyof typeof FLAGS], string>> = {};
  const positional: string[] = [];
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i] ?? "";
    if (!(a in FLAGS)) {
      if (a.startsWith("--")) throw new InputError(`unknown flag ${a}\n${USAGE}`);
      positional.push(a);
      continue;
    }
    const value = argv[++i];
    if (value === undefined) throw new InputError(`${a} needs a value\n${USAGE}`);
    got[FLAGS[a as keyof typeof FLAGS]] = value;
  }
  const [orgJson, ...extra] = positional;
  if (orgJson === undefined || extra.length) throw new InputError(`need exactly one org.json\n${USAGE}`);
  if (got.orgPlan === undefined) throw new InputError(`--org-plan is required\n${USAGE}`);
  if (got.outDir === undefined) throw new InputError(`--out-dir is required\n${USAGE}`);
  return {
    orgJson,
    orgPlan: got.orgPlan,
    outDir: got.outDir,
    defaultTier: got.defaultTier ?? "dev",
    policy: got.policy ?? DEFAULT_POLICY,
  };
}

export type Out = { log(line: string): void; error(line: string): void };

export async function main(argv: readonly string[], out: Out = console): Promise<number> {
  let args: Args;
  let result: Result;
  let labels: Map<string, string>;
  try {
    args = parseArgs(argv);
    const policy = await loadPolicy(args.policy);
    if (!policy.orgPlans.includes(args.orgPlan)) {
      throw new InputError(`--org-plan must be one of: ${policy.orgPlans.join(", ")}`);
    }
    if (!policy.colors.has(args.defaultTier)) {
      throw new InputError(`--default-tier must be one of: ${[...policy.colors.keys()].join(", ")}`);
    }
    const org = await loadJson(args.orgJson, "org.json");
    result = await build(org, policy, args.defaultTier);
    const o = obj(org);
    const saNames = o.service_accounts ?? {};
    if (!isObj(saNames)) throw new InputError("org.json 'service_accounts' must be an object of id -> name");
    const raw = new Map<string, string>();
    for (const [k, u] of loadUsers(o)) raw.set(k, String(u.email ?? ""));
    for (const [k, v] of Object.entries(saNames)) raw.set(k, String(v));
    labels = new Map(
      [...raw].filter(([, v]) => v.trim()).map(([k, v]) => [k, v.trim().split(/\s+/).join(" ")]),
    );
  } catch (e) {
    if (!(e instanceof InputError)) throw e;
    out.error(`error: ${e.message}`);
    return 2;
  }

  const dir = args.outDir.replace(/\/+$/, "");
  await Bun.write(`${dir}/workspaces.yaml`, renderYaml(result, args.orgPlan, labels));
  await Bun.write(`${dir}/imports.tf`, renderImports(result));

  const warnings = renderWarnings(result);
  if (warnings) out.error(warnings);
  out.log(`wrote ${dir}/workspaces.yaml and ${dir}/imports.tf (${result.workspaces.length} workspaces)`);
  return 0;
}

if (import.meta.main) process.exitCode = await main(Bun.argv.slice(2));
