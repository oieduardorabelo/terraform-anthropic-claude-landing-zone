// Add workspace members and service account memberships to org.json.
//
// Provider anthropic 0.1.0 has no data source for these (upstream PR
// https://github.com/anthropics/terraform-provider-anthropic/pull/12 adds them),
// so this script reads them from the Admin API (read-only GET calls):
//   GET /v1/organizations/workspaces/{workspace_id}/members
//   GET /v1/organizations/workspaces/{workspace_id}/service_accounts
//
// Usage:
//   ANTHROPIC_AUTH_TOKEN=<org:admin access token> bun fetch-memberships.ts org.json
// The token must come from an `ant` login with the org:admin scope. Admin API
// keys do not work: the API refuses them for workspace service accounts.
// Edits org.json in place. Bun only, no packages. The token is read from the
// environment and never written to disk. ANTHROPIC_BASE_URL overrides the API URL.

const API_VERSION = "2023-06-01";
const PAGE_LIMIT = 100;

type Page = Record<string, unknown>;

// The two endpoints page differently. One entry per paging style:
// the query param for the next page, and how to read the next cursor (null = last page).
type Paging = "after_id" | "cursor";
const PAGING: Record<Paging, { param: string; next(page: Page): string | null }> = {
  after_id: { param: "after_id", next: (p) => (p.has_more && typeof p.last_id === "string" ? p.last_id : null) },
  cursor: { param: "page", next: (p) => (typeof p.next_page === "string" && p.next_page ? p.next_page : null) },
};

// One table: org.json field -> API path suffix, paging style, fields kept from each item.
// `implicit` is null, not false, for an explicit membership.
const MEMBERSHIPS = {
  members: { suffix: "members", paging: "after_id", keep: ["user_id", "workspace_role"] },
  service_accounts: { suffix: "service_accounts", paging: "cursor", keep: ["service_account_id", "workspace_role", "implicit"] },
} as const satisfies Record<string, { suffix: string; paging: Paging; keep: readonly string[] }>;

export type Getter = (pathAndQuery: string) => Promise<Page>;

/** The API answered with an error status. */
export class ApiError extends Error {
  constructor(readonly status: number, readonly url: string) {
    super(`API returned ${status} for ${url}`);
  }
}

export function httpGetter(baseUrl: string, token: string): Getter {
  return async (pathAndQuery) => {
    const url = baseUrl.replace(/\/+$/, "") + pathAndQuery;
    const resp = await fetch(url, {
      headers: { Authorization: `Bearer ${token}`, "anthropic-version": API_VERSION },
      signal: AbortSignal.timeout(60_000),
    });
    if (!resp.ok) throw new ApiError(resp.status, url);
    return (await resp.json()) as Page;
  };
}

/** Follow pages in the endpoint's paging style (see PAGING). */
export async function listAll(get: Getter, path: string, paging: Paging): Promise<unknown[]> {
  const { param, next } = PAGING[paging];
  const items: unknown[] = [];
  let cursor: string | null = null;
  do {
    const query = new URLSearchParams({ limit: String(PAGE_LIMIT), ...(cursor ? { [param]: cursor } : {}) });
    const page = await get(`${path}?${query}`);
    if (Array.isArray(page.data)) items.push(...page.data);
    cursor = next(page);
  } while (cursor);
  return items;
}

type Org = { workspaces: Record<string, unknown>[] };

export async function fill(org: Org, get: Getter): Promise<Org> {
  for (const ws of org.workspaces) {
    if (ws.is_default) continue; // generate.ts skips the default workspace
    const wsPath = `/v1/organizations/workspaces/${encodeURIComponent(String(ws.id))}`;
    for (const [field, { suffix, paging, keep }] of Object.entries(MEMBERSHIPS)) {
      const items = await listAll(get, `${wsPath}/${suffix}`, paging);
      ws[field] = items.map((item) => {
        const src = item as Record<string, unknown>;
        return Object.fromEntries(keep.filter((k) => k in src).map((k) => [k, src[k]]));
      });
    }
  }
  return org;
}

/** JSON like Python json.dumps(indent=2, sort_keys=True), so diffs of org.json stay small. */
function sortedJson(value: unknown): string {
  const sort = (v: unknown): unknown =>
    Array.isArray(v)
      ? v.map(sort)
      : typeof v === "object" && v !== null
        ? Object.fromEntries(Object.keys(v).sort().map((k) => [k, sort((v as Record<string, unknown>)[k])]))
        : v;
  return JSON.stringify(sort(value), null, 2) + "\n";
}

export type Out = { error(line: string): void };

export async function main(argv: readonly string[], out: Out = console, get?: Getter): Promise<number> {
  if (argv.length !== 1 || argv[0] === undefined) {
    out.error("usage: fetch-memberships.ts org.json");
    return 2;
  }
  const path = argv[0];
  const token = Bun.env.ANTHROPIC_AUTH_TOKEN;
  if (!token && !get) {
    out.error(
      "error: set ANTHROPIC_AUTH_TOKEN to an org:admin access token from your `ant` admin profile " +
        "(Admin API keys are refused for workspace service accounts)",
    );
    return 2;
  }
  let org: Org;
  try {
    const raw: unknown = JSON.parse(await Bun.file(path).text());
    if (typeof raw !== "object" || raw === null || !Array.isArray((raw as Org).workspaces)) {
      throw new TypeError("no 'workspaces' list");
    }
    org = raw as Org;
  } catch (e) {
    out.error(`error: bad org.json: ${(e as Error).message}`);
    return 2;
  }
  try {
    await fill(org, get ?? httpGetter(Bun.env.ANTHROPIC_BASE_URL ?? "https://api.anthropic.com", token ?? ""));
  } catch (e) {
    out.error(e instanceof ApiError ? `error: ${e.message}` : `error: cannot reach API: ${(e as Error).message}`);
    return 1;
  }
  await Bun.write(path, sortedJson(org));
  return 0;
}

if (import.meta.main) process.exitCode = await main(Bun.argv.slice(2));
