#!/usr/bin/env python3
"""check-version-steps.py <base-dir> <head-dir>

Rejects downgrades and skipped minor versions. Majors are left to a human:
Renovate never auto-merges them.
"""
import sys
import yaml

failed = False


def version(path):
    for doc in yaml.safe_load_all(open(path)):
        if doc and doc["kind"] == "HelmRelease":
            return doc["spec"]["chart"]["spec"]["version"]
    sys.exit(f"no HelmRelease in {path}")


for name in ("cilium", "cert-manager"):
    path = f"infrastructure/{name}/release.yaml"
    old, new = (version(f"{d}/{path}") for d in sys.argv[1:3])
    a, b = (tuple(map(int, v.lstrip("v").split("-")[0].split("."))) for v in (old, new))
    problem = None
    if b < a:
        problem = "is a downgrade"
    elif a[0] == b[0] and b[1] - a[1] > 1:
        problem = "skips a minor version"
    print(f"{name}: {old} -> {new}" + (f"  FAIL: {problem}" if problem else ""))
    failed |= bool(problem)

sys.exit(1 if failed else 0)
