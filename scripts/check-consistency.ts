// Values that must be equal in files that can't read each other.
//
// terramate.tm.hcl is the source for the OIDC audience. Every CI file present
// (a customer repo keeps one of the two) must use the same audience and, if both
// are present, the same tool versions. Exit 1 on any mismatch.

const ROOT = `${import.meta.dir}/..`;

type Source = "terramate" | "gitlab" | "github";
const FILES: Record<Source, string> = {
  terramate: `${ROOT}/terramate.tm.hcl`,
  gitlab: `${ROOT}/.gitlab-ci.yml`,
  github: `${ROOT}/.github/workflows/claude-org.yml`,
};
const AUDIENCE: Record<Source, RegExp> = {
  terramate: /anthropic_oidc_audience\s*=\s*"([^"]+)"/g,
  gitlab: /aud:\s*(\S+)/g,
  github: /ANTHROPIC_OIDC_AUDIENCE:\s*(\S+)/g,
};
const CI: readonly Source[] = ["gitlab", "github"];
const VERSIONS = [
  "TERRAFORM_VERSION", "TERRAMATE_VERSION", "BUN_VERSION", "TYPESCRIPT_VERSION", "BETTERLEAKS_VERSION", "BETTERLEAKS_SHA256",
] as const;

const findAll = (text: string, re: RegExp) => [...text.matchAll(re)].map((m) => m[1] ?? "");
const sameSet = (a: string[], b: string[]) => {
  const [sa, sb] = [new Set(a), new Set(b)];
  return sa.size === sb.size && [...sa].every((x) => sb.has(x));
};

export async function check(): Promise<string[]> {
  const errors: string[] = [];
  const text = new Map<Source, string>();
  for (const [name, path] of Object.entries(FILES) as [Source, string][]) {
    const f = Bun.file(path);
    if (await f.exists()) text.set(name, await f.text());
  }
  const ci = CI.filter((name) => text.has(name));
  if (!ci.length) errors.push("no CI file found (.gitlab-ci.yml or .github/workflows/claude-org.yml)");

  const audiences = new Map((["terramate", ...ci] as Source[]).map((n) => [n, findAll(text.get(n) ?? "", AUDIENCE[n])]));
  const source = audiences.get("terramate") ?? [];
  if (source.length !== 1) errors.push(`terramate.tm.hcl: expected one anthropic_oidc_audience, found ${JSON.stringify(source)}`);
  for (const [name, found] of audiences) {
    if (!found.length || !sameSet(found, source)) {
      errors.push(`${FILES[name].split("/").pop()}: audience ${JSON.stringify(found)} != ${JSON.stringify(source)}`);
    }
  }
  for (const v of VERSIONS) {
    const seen = Object.fromEntries(ci.map((n) => [n, findAll(text.get(n) ?? "", new RegExp(`${v}:\\s*"([^"]+)"`, "g"))]));
    const values = new Set(Object.values(seen).flat());
    if (ci.length && (values.size !== 1 || !Object.values(seen).every((x) => x.length))) {
      errors.push(`${v} differs between CI files: ${JSON.stringify(seen)}`);
    }
  }
  return errors;
}

if (import.meta.main) {
  const errors = await check();
  for (const e of errors) console.error(`consistency: ${e}`);
  process.exitCode = errors.length ? 1 : 0;
}
