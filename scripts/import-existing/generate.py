#!/usr/bin/env python3
"""Turn org.json (from discover/ + fetch_memberships.py) into workspaces.yaml and imports.tf.

Usage:
  python3 generate.py org.json --org-plan console --out-dir out/ [--default-tier dev] [--policy PATH]

Stdlib only. Exit 0 = files written (warnings may be printed to stderr).
Exit 2 = bad input; nothing written.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from dataclasses import dataclass, field
from enum import Enum
from pathlib import Path

DEFAULT_POLICY = Path(__file__).resolve().parent / ".." / ".." / "modules" / "policy" / "policy.json"
# Claim names, default events and fixed values of modules/ci-federation (one source).
CI_FACTS = Path(__file__).resolve().parent / ".." / ".." / "modules" / "ci-federation" / "platforms.json"
# Names the root stack gives a workspace's pipeline identity: "<key>-ci" in
# live/*/org/main.tf, plus "-issuer" / "-rule" in modules/ci-federation.
CI_NAMES = {"service_account": "{key}-ci", "issuer": "{key}-ci-issuer", "rule": "{key}-ci-rule"}
CONDITION_RE = re.compile(r"^claims\.([a-z_]+) in (\[.*\])$")
# Org roles that already hold a role in every workspace. The API rejects
# adding or removing them as workspace members, so they are not imported.
# Values from the `role` attribute of the anthropic_organization_users data source.
ORG_ROLES_IN_EVERY_WORKSPACE = frozenset({"admin", "billing"})
ID_RE = re.compile(r"^[A-Za-z0-9_-]+$")
PLAIN_YAML_RE = re.compile(r"^[A-Za-z][A-Za-z0-9_-]*$")
YAML_RESERVED = {"true", "false", "null", "yes", "no", "on", "off", "y", "n", "~"}
MODULE = 'module.workspace["{key}"]'
CI_MODULE = 'module.workspace_ci["{key}"]'


class InputError(Exception):
    """Bad input. Message is shown to the person; exit code 2."""


class Warn(Enum):
    COLOR_CHANGE = "color_change"
    TAGS_CHANGE = "tags_change"
    ROLE_NOT_ALLOWED = "role_not_allowed"
    KEY_RENAMED = "key_renamed"
    SKIPPED_DEFAULT = "skipped_default"
    SKIPPED_ORG_ROLE = "skipped_org_role"
    CI_NOT_MATCHED = "ci_not_matched"


# One table: header text for each warning kind.
WARN_HEADERS = {
    Warn.COLOR_CHANGE: "display_color matches no tier; using --default-tier. First plan will change the color:",
    Warn.TAGS_CHANGE: "existing `tier` tag differs from the picked tier. First plan will change it:",
    Warn.ROLE_NOT_ALLOWED: "member role not allowed by the tier. Plan will FAIL validation; pick another tier or role:",
    Warn.KEY_RENAMED: "two workspace names give the same key; added a number suffix:",
    Warn.SKIPPED_DEFAULT: "org default workspace skipped (not managed by Terraform):",
    Warn.SKIPPED_ORG_ROLE: "member skipped: org admins and billing members hold a role in every workspace "
                           "(the API rejects managing them):",
    Warn.CI_NOT_MATCHED: "service account is the target of a federation rule that is not a ci-federation identity. "
                         "Kept as a workspace service account; the rule, issuer and service account stay out of Terraform:",
}


@dataclass
class Policy:
    colors: dict[str, str]  # tier -> lowercase color
    allowed_roles: dict[str, set[str]]  # tier -> roles
    org_plans: list[str]
    workspace_roles: tuple[str, ...]  # every provider workspace_role


@dataclass
class Ci:
    """A pipeline identity made by modules/ci-federation."""
    repository: str
    repository_id: str
    owner_id: str
    branch: str
    events: list[str] | None  # None = platform default
    service_account_id: str
    issuer_id: str
    rule_id: str


@dataclass
class Workspace:
    key: str
    id: str
    name: str
    tier: str
    members: dict[str, str]
    service_accounts: dict[str, str]
    tags: dict[str, str]
    ci: Ci | None = None


@dataclass
class Result:
    workspaces: list[Workspace] = field(default_factory=list)
    warnings: dict[Warn, list[str]] = field(default_factory=dict)

    def warn(self, kind: Warn, line: str) -> None:
        self.warnings.setdefault(kind, []).append(line)


def load_json(path: Path, what: str):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError:
        raise InputError(f"{what} not found: {path}")
    except json.JSONDecodeError as e:
        raise InputError(f"{what} is not valid JSON ({path}): {e}")


def load_policy(path: Path) -> Policy:
    raw = load_json(path, "policy file")
    try:
        tiers = raw["tiers"]
        colors = {t: str(v["display_color"]).lower() for t, v in tiers.items()}
        allowed = {t: set(v["allowed_workspace_roles"]) for t, v in tiers.items()}
        plans = sorted(raw["spend_scopes"])
        roles = tuple(raw["workspace_roles"])
    except (KeyError, TypeError, AttributeError) as e:
        raise InputError(f"policy file {path} has wrong shape (need workspace_roles, tiers.<tier>.display_color, "
                         f"tiers.<tier>.allowed_workspace_roles, spend_scopes): {e}")
    if not tiers or not plans or not roles:
        raise InputError(f"policy file {path} has no tiers, no spend_scopes or no workspace_roles")
    return Policy(colors=colors, allowed_roles=allowed, org_plans=plans, workspace_roles=roles)


def slug(name: str) -> str:
    s = re.sub(r"[^a-z0-9]+", "-", name.lower()).strip("-")
    if not s or not s[0].isalpha():
        s = f"ws-{s}".rstrip("-")
    return s


def check_id(value, what: str) -> str:
    if not isinstance(value, str) or not ID_RE.match(value):
        raise InputError(f"bad {what}: {value!r} (expected letters, digits, _ or -)")
    return value


def check_role(value, where: str, policy: Policy) -> str:
    if value not in policy.workspace_roles:
        raise InputError(f"bad workspace_role {value!r} at {where}; allowed: {', '.join(policy.workspace_roles)}")
    return value


def load_users(org: dict) -> dict[str, dict]:
    """org.json 'users': user_id -> {email, role} (from discover/)."""
    users = org.get("users") or {}
    if not isinstance(users, dict) or not all(isinstance(u, dict) for u in users.values()):
        raise InputError("org.json 'users' must be an object of user_id -> {email, role}. "
                         "Run discover/ again.")
    return users


def pick_tier(color: str, policy: Policy) -> str | None:
    """Tier whose color matches, else None (caller uses default_tier)."""
    for tier, tier_color in policy.colors.items():
        if tier_color == (color or "").lower():
            return tier
    return None


def load_ci_facts(path: Path = CI_FACTS) -> dict:
    raw = load_json(path, "ci-federation platforms file")
    try:
        return {"fixed": raw["fixed"], "platforms": raw["platforms"]}
    except (KeyError, TypeError) as e:
        raise InputError(f"{path} has wrong shape (need fixed, platforms): {e}")


def match_ci(rule: dict, key: str, ws_id: str, org: dict, facts: dict) -> tuple[Ci | None, str]:
    """Ci when the rule is exactly what modules/ci-federation makes for `key`, else (None, reason)."""
    names = {k: v.format(key=key) for k, v in CI_NAMES.items()}
    sid = rule.get("service_account_id")
    issuer = (org.get("federation_issuers") or {}).get(rule.get("issuer_id"), {})
    if rule.get("oauth_scope") != facts["fixed"]["oauth_scope"]:
        return None, f"scope {rule.get('oauth_scope')}"
    if rule.get("all_workspaces") or rule.get("workspace_ids") != [ws_id]:
        return None, "not bound to this one workspace"
    if (org.get("service_accounts") or {}).get(sid) != names["service_account"]:
        return None, f"service account name is not {names['service_account']}"
    if issuer.get("name") != names["issuer"] or rule.get("name") != names["rule"]:
        return None, f"issuer/rule names are not {names['issuer']} / {names['rule']}"
    claims = rule.get("claims") or {}
    for platform, f in facts["platforms"].items():
        ids = (f["repository_claim"], f["repository_id_claim"], f["owner_id_claim"])
        if set(claims) != set(ids) | {"ref"} | set(f["extra_claims"]):
            continue
        if any(claims.get(k) != v for k, v in f["extra_claims"].items()):
            continue
        if f["default_issuer_url"] and issuer.get("issuer_url") != f["default_issuer_url"]:
            continue
        ref = claims["ref"]
        if not ref.startswith(f["ref_prefix"]):
            continue
        m = CONDITION_RE.match(rule.get("condition") or "")
        if not m or m.group(1) != f["event_claim"]:
            return None, f"{platform} rule without an event condition (made by an older version?)"
        events = json.loads(m.group(2))
        return Ci(
            repository=claims[ids[0]], repository_id=claims[ids[1]], owner_id=claims[ids[2]],
            branch=ref[len(f["ref_prefix"]):],
            events=None if events == f["default_events"] else events,
            service_account_id=sid, issuer_id=rule["issuer_id"], rule_id=rule["id"],
        ), ""
    return None, "claims do not match a ci_platform (repo name, repo ID, owner ID, ref)"


def attach_ci(result: Result, org: dict, facts: dict) -> None:
    """Move pipeline identities from service_accounts to ws.ci."""
    rules = org.get("federation_rules") or []
    if not isinstance(rules, list):
        raise InputError("org.json 'federation_rules' must be a list. Run discover/ again.")
    for ws in result.workspaces:
        for rule in sorted(rules, key=lambda r: str(r.get("id"))):
            sid = rule.get("service_account_id")
            if sid not in ws.service_accounts or ws.id not in (rule.get("workspace_ids") or []):
                continue
            ci, reason = match_ci(rule, ws.key, ws.id, org, facts)
            if ci and ws.ci is None and ws.service_accounts[sid] == facts["fixed"]["workspace_role"]:
                ws.ci = ci
                del ws.service_accounts[sid]
            else:
                result.warn(Warn.CI_NOT_MATCHED, f"{ws.key}: {sid} rule {rule.get('id')} ({reason or 'second identity'})")


def build(org: dict, policy: Policy, default_tier: str, facts: dict | None = None) -> Result:
    if not isinstance(org, dict) or not isinstance(org.get("workspaces"), list):
        raise InputError("org.json must be an object with a 'workspaces' list (output of discover/)")

    users = load_users(org)
    result = Result()
    raw_list = sorted(org["workspaces"], key=lambda w: (str(w.get("name", "")), str(w.get("id", ""))))
    used_keys: set[str] = set()

    for i, w in enumerate(raw_list):
        if not isinstance(w, dict):
            raise InputError(f"workspaces[{i}] is not an object")
        ws_id = check_id(w.get("id"), f"workspace id at workspaces[{i}]")
        name = w.get("name")
        if not isinstance(name, str) or not name:
            raise InputError(f"workspace {ws_id} has no name")
        if w.get("is_default"):
            result.warn(Warn.SKIPPED_DEFAULT, f"{name} ({ws_id})")
            continue
        if "members" not in w or "service_accounts" not in w:
            raise InputError(f"workspace {ws_id} has no members/service_accounts. "
                             "Run fetch_memberships.py on org.json first.")

        base = slug(name)
        key, n = base, 2
        while key in used_keys:
            key, n = f"{base}-{n}", n + 1
        used_keys.add(key)
        if key != base:
            result.warn(Warn.KEY_RENAMED, f"{name} ({ws_id}) -> {key}")

        color = w.get("display_color") or ""
        tier = pick_tier(color, policy)
        if tier is None:
            tier = default_tier
            result.warn(Warn.COLOR_CHANGE, f"{key}: {color or '(none)'} -> {policy.colors[tier]} ({tier})")

        # The module sets the `tier` tag itself; carry every other tag over so
        # the first plan shows no tag change.
        tags = dict(w.get("tags") or {})
        old_tier = tags.pop("tier", None)
        if old_tier != tier:
            result.warn(Warn.TAGS_CHANGE, f"{key}: tier tag {old_tier or '(none)'} -> {tier}")

        members: dict[str, str] = {}
        if not isinstance(w["members"], list) or not isinstance(w["service_accounts"], list):
            raise InputError(f"workspace {ws_id}: members and service_accounts must be lists")
        for m in w["members"]:
            if not isinstance(m, dict):
                raise InputError(f"workspace {ws_id}: member entry is not an object")
            uid = check_id(m.get("user_id"), f"user_id in workspace {ws_id}")
            org_role = users.get(uid, {}).get("role")
            if org_role in ORG_ROLES_IN_EVERY_WORKSPACE:
                # Checked before the role: these members may show workspace_billing.
                result.warn(Warn.SKIPPED_ORG_ROLE, f"{key}: {uid} (org role {org_role})")
                continue
            role = check_role(m.get("workspace_role"), f"workspace {ws_id} member {uid}", policy)
            members[uid] = role
            if role not in policy.allowed_roles[tier]:
                result.warn(Warn.ROLE_NOT_ALLOWED, f"{key} ({tier}): {uid} has {role}")

        service_accounts: dict[str, str] = {}
        for s in w["service_accounts"]:
            if not isinstance(s, dict):
                raise InputError(f"workspace {ws_id}: service account entry is not an object")
            if s.get("implicit"):
                continue  # implicit default-workspace membership; can't be managed
            sid = check_id(s.get("service_account_id"), f"service_account_id in workspace {ws_id}")
            service_accounts[sid] = check_role(s.get("workspace_role"), f"workspace {ws_id} service account {sid}", policy)

        result.workspaces.append(Workspace(key, ws_id, name, tier, members, service_accounts, tags))

    result.workspaces.sort(key=lambda ws: ws.key)
    attach_ci(result, org, facts or load_ci_facts())
    return result


def scalar(s: str) -> str:
    """YAML scalar: plain when safe, else JSON double-quoted (valid YAML)."""
    if PLAIN_YAML_RE.match(s) and s.lower() not in YAML_RESERVED:
        return s
    return json.dumps(s, ensure_ascii=False)


def render_yaml(result: Result, org_plan: str, labels: dict[str, str]) -> str:
    lines = [
        "# Generated by scripts/import-existing/generate.py. Review before use.",
        f"org_plan: {scalar(org_plan)}",
        "workspaces:" if result.workspaces else "workspaces: {}",
    ]

    def block(title: str, entries: dict[str, str]) -> None:
        if not entries:
            lines.append(f"    {title}: {{}}")
            return
        lines.append(f"    {title}:")
        for k in sorted(entries):
            note = f"  # {labels[k]}" if k in labels else ""
            lines.append(f"      {scalar(k)}: {entries[k]}{note}")

    for ws in result.workspaces:
        lines.append(f"  {scalar(ws.key)}:")
        lines.append(f"    name: {json.dumps(ws.name, ensure_ascii=False)}")
        lines.append(f"    tier: {ws.tier}")
        block("members", ws.members)
        block("service_accounts", ws.service_accounts)
        if ws.tags:
            lines.append("    tags:")
            for k in sorted(ws.tags):
                lines.append(f"      {scalar(k)}: {scalar(str(ws.tags[k]))}")
        if ws.ci:
            lines.append("    ci:")
            lines.append(f"      repository: {json.dumps(ws.ci.repository)}")
            lines.append(f"      repository_id: {json.dumps(ws.ci.repository_id)}")
            lines.append(f"      owner_id: {json.dumps(ws.ci.owner_id)}")
            lines.append(f"      branch: {json.dumps(ws.ci.branch)}")
            if ws.ci.events is not None:
                lines.append(f"      events: {json.dumps(ws.ci.events)}")
    return "\n".join(lines) + "\n"


def render_imports(result: Result) -> str:
    blocks = ["# Generated by scripts/import-existing/generate.py. Delete after the first apply.\n"]

    def imp(to: str, id_: str) -> None:
        blocks.append(f'import {{\n  to = {to}\n  id = "{id_}"\n}}\n')

    for ws in result.workspaces:
        mod = MODULE.format(key=ws.key)
        imp(f"{mod}.anthropic_workspace.this", ws.id)
        for uid in sorted(ws.members):
            imp(f'{mod}.anthropic_workspace_member.this["{uid}"]', f"{ws.id}/{uid}")
        for sid in sorted(ws.service_accounts):
            imp(f'{mod}.anthropic_workspace_service_account.this["{sid}"]', f"{ws.id}/{sid}")
        if ws.ci:
            ci_mod = CI_MODULE.format(key=ws.key)
            imp(f"{ci_mod}.anthropic_federation_issuer.this", ws.ci.issuer_id)
            imp(f"{ci_mod}.anthropic_service_account.this", ws.ci.service_account_id)
            imp(f"{ci_mod}.anthropic_workspace_service_account.this", f"{ws.id}/{ws.ci.service_account_id}")
            imp(f"{ci_mod}.anthropic_federation_rule.this", ws.ci.rule_id)
    return "\n".join(blocks)


def render_warnings(result: Result) -> str:
    out = []
    for kind in Warn:  # stable order
        for_kind = result.warnings.get(kind)
        if for_kind:
            out.append(f"WARNING [{kind.value}] {WARN_HEADERS[kind]}")
            out.extend(f"  - {line}" for line in for_kind)
    return "\n".join(out)


def main(argv: list[str] | None = None) -> int:
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("org_json", type=Path)
    p.add_argument("--org-plan", required=True, help="org plan, a key of spend_scopes in policy.json")
    p.add_argument("--out-dir", required=True, type=Path)
    p.add_argument("--default-tier", default="dev", help="tier for workspaces whose color matches no tier")
    p.add_argument("--policy", type=Path, default=DEFAULT_POLICY, help="path to modules/policy/policy.json")
    args = p.parse_args(argv)

    try:
        policy = load_policy(args.policy)
        if args.org_plan not in policy.org_plans:
            raise InputError(f"--org-plan must be one of: {', '.join(policy.org_plans)}")
        if args.default_tier not in policy.colors:
            raise InputError(f"--default-tier must be one of: {', '.join(policy.colors)}")
        org = load_json(args.org_json, "org.json")
        result = build(org, policy, args.default_tier)
        sa_names = org.get("service_accounts") or {}
        if not isinstance(sa_names, dict):
            raise InputError("org.json 'service_accounts' must be an object of id -> name")
        labels = {k: str(u.get("email", "")) for k, u in load_users(org).items()}
        labels.update({k: str(v) for k, v in sa_names.items()})
        labels = {k: " ".join(v.split()) for k, v in labels.items() if v.strip()}
    except InputError as e:
        print(f"error: {e}", file=sys.stderr)
        return 2

    args.out_dir.mkdir(parents=True, exist_ok=True)
    (args.out_dir / "workspaces.yaml").write_text(render_yaml(result, args.org_plan, labels), encoding="utf-8")
    (args.out_dir / "imports.tf").write_text(render_imports(result), encoding="utf-8")

    warnings = render_warnings(result)
    if warnings:
        print(warnings, file=sys.stderr)
    print(f"wrote {args.out_dir / 'workspaces.yaml'} and {args.out_dir / 'imports.tf'} "
          f"({len(result.workspaces)} workspaces)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
