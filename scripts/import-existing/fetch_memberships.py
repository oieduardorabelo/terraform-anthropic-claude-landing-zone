#!/usr/bin/env python3
"""Add workspace members and service account memberships to org.json.

Provider anthropic 0.1.0 has no data source for these (upstream PR
https://github.com/anthropics/terraform-provider-anthropic/pull/12 adds them),
so this script reads
them from the Admin API (read-only GET calls):
  GET /v1/organizations/workspaces/{workspace_id}/members
  GET /v1/organizations/workspaces/{workspace_id}/service_accounts

Usage:
  ANTHROPIC_AUTH_TOKEN=<org:admin access token> python3 fetch_memberships.py org.json
The token must come from an `ant` login with the org:admin scope. Admin API
keys do not work: the API refuses them for workspace service accounts.
Edits org.json in place. Stdlib only. The token is read from the environment
and never written to disk. ANTHROPIC_BASE_URL overrides the API URL.
"""

from __future__ import annotations

import json
import os
import sys
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path
from typing import Callable

API_VERSION = "2023-06-01"
PAGE_LIMIT = 100

# The two endpoints page differently. One entry per paging style:
# (query param for the next page, function that reads the next cursor or None).
PAGING = {
    "after_id": ("after_id", lambda page: page.get("last_id") if page.get("has_more") else None),
    "cursor": ("page", lambda page: page.get("next_page")),
}

# One table: org.json field -> (API path suffix, paging style, fields kept from each item).
# `implicit` is null, not false, for an explicit membership.
MEMBERSHIPS = {
    "members": ("members", "after_id", ("user_id", "workspace_role")),
    "service_accounts": ("service_accounts", "cursor", ("service_account_id", "workspace_role", "implicit")),
}

Getter = Callable[[str], dict]


def http_getter(base_url: str, token: str) -> Getter:
    def get(path_and_query: str) -> dict:
        req = urllib.request.Request(
            base_url.rstrip("/") + path_and_query,
            headers={"Authorization": f"Bearer {token}", "anthropic-version": API_VERSION},
        )
        with urllib.request.urlopen(req, timeout=60) as resp:
            return json.loads(resp.read())

    return get


def list_all(get: Getter, path: str, paging: str) -> list[dict]:
    """Follow pages in the endpoint's paging style (see PAGING)."""
    param, next_cursor = PAGING[paging]
    items: list[dict] = []
    cursor = None
    while True:
        query = {"limit": PAGE_LIMIT, **({param: cursor} if cursor else {})}
        page = get(f"{path}?{urllib.parse.urlencode(query)}")
        items.extend(page.get("data") or [])
        cursor = next_cursor(page)
        if not cursor:
            return items


def fill(org: dict, get: Getter) -> dict:
    for ws in org["workspaces"]:
        if ws.get("is_default"):
            continue  # generate.py skips the default workspace
        ws_path = f"/v1/organizations/workspaces/{urllib.parse.quote(ws['id'], safe='')}"
        for field, (suffix, paging, keep) in MEMBERSHIPS.items():
            items = list_all(get, f"{ws_path}/{suffix}", paging)
            ws[field] = [{k: item.get(k) for k in keep if k in item} for item in items]
    return org


def main(argv: list[str] | None = None) -> int:
    argv = sys.argv[1:] if argv is None else argv
    if len(argv) != 1:
        print("usage: fetch_memberships.py org.json", file=sys.stderr)
        return 2
    token = os.environ.get("ANTHROPIC_AUTH_TOKEN")
    if not token:
        print("error: set ANTHROPIC_AUTH_TOKEN to an org:admin access token from your `ant` admin profile "
              "(Admin API keys are refused for workspace service accounts)", file=sys.stderr)
        return 2
    path = Path(argv[0])
    try:
        org = json.loads(path.read_text(encoding="utf-8"))
        get = http_getter(os.environ.get("ANTHROPIC_BASE_URL", "https://api.anthropic.com"), token)
        fill(org, get)
    except urllib.error.HTTPError as e:  # before OSError: HTTPError is an OSError
        print(f"error: API returned {e.code} for {e.url}", file=sys.stderr)
        return 1
    except urllib.error.URLError as e:
        print(f"error: cannot reach API: {e.reason}", file=sys.stderr)
        return 1
    except (OSError, json.JSONDecodeError, KeyError, TypeError) as e:
        print(f"error: bad org.json: {e}", file=sys.stderr)
        return 2
    path.write_text(json.dumps(org, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    print(f"updated {path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
