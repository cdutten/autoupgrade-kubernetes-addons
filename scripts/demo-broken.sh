#!/usr/bin/env bash
# A change that installs cleanly, with healthy pods, but silently stops
# enforcing NetworkPolicy. The gate must reject it.
source "$(dirname "$0")/lib.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cp -r "$ROOT/infrastructure" "$work/"
python3 - "$work/infrastructure/cilium/release.yaml" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read().replace("  values:\n", "  values:\n    policyEnforcementMode: never\n    rollOutCiliumPods: true\n")
open(p, "w").write(s)
PY
"$ROOT/scripts/upgrade-test.sh" "$ROOT" "$work"
