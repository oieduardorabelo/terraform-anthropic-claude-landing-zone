#!/usr/bin/env python3
"""Values that must be equal in files that can't read each other.

terramate.tm.hcl is the source for the OIDC audience. Every CI file present
(a customer repo keeps one of the two) must use the same audience and, if both
are present, the same tool versions. Exit 1 on any mismatch.
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FILES = {
    "terramate": ROOT / "terramate.tm.hcl",
    "gitlab": ROOT / ".gitlab-ci.yml",
    "github": ROOT / ".github/workflows/claude-org.yml",
}
AUDIENCE = {
    "terramate": r'anthropic_oidc_audience\s*=\s*"([^"]+)"',
    "gitlab": r"aud:\s*(\S+)",
    "github": r"ANTHROPIC_OIDC_AUDIENCE:\s*(\S+)",
}
VERSIONS = ("TERRAFORM_VERSION", "TERRAMATE_VERSION")


def find(name: str, pattern: str) -> list[str]:
    return re.findall(pattern, FILES[name].read_text())


def main() -> int:
    errors = []
    ci = [name for name in ("gitlab", "github") if FILES[name].exists()]
    if not ci:
        errors.append("no CI file found (.gitlab-ci.yml or .github/workflows/claude-org.yml)")
    audiences = {name: find(name, AUDIENCE[name]) for name in ["terramate", *ci]}
    source = audiences["terramate"]
    if len(source) != 1:
        errors.append(f"terramate.tm.hcl: expected one anthropic_oidc_audience, found {source}")
    for name, found in audiences.items():
        if not found or set(found) != set(source):
            errors.append(f"{FILES[name].name}: audience {found} != {source}")
    for var in VERSIONS:
        pat = rf'{var}:\s*"([^"]+)"'
        seen = {name: find(name, pat) for name in ci}
        if ci and (len({v for vals in seen.values() for v in vals}) != 1 or not all(seen.values())):
            errors.append(f"{var} differs between CI files: {seen}")
    for e in errors:
        print(f"consistency: {e}", file=sys.stderr)
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
