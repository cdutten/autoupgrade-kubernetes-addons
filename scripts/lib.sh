# Shared by the other scripts. Source it, don't run it.
set -euo pipefail

FLUX_VERSION=v2.10.2
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)

log() { printf '\n==> %s\n' "$*"; }
die() { printf '\nFAIL: %s\n' "$*" >&2; exit 1; }

# release_field <release.yaml> <version|values>
release_field() {
  python3 - "$1" "$2" <<'PY'
import json, sys, yaml
for doc in yaml.safe_load_all(open(sys.argv[1])):
    if doc and doc["kind"] == "HelmRelease":
        spec = doc["spec"]
        print(spec["chart"]["spec"]["version"] if sys.argv[2] == "version"
              else json.dumps(spec.get("values", {})))
PY
}

# wait_release <namespace> <name> <version>: Flux has deployed exactly this version.
wait_release() {
  local ns=$1 name=$2 want=$3 state
  for _ in $(seq 1 120); do
    state=$(kubectl -n "$ns" get helmrelease "$name" -o json | python3 -c '
import json, sys
r = json.load(sys.stdin); s = r.get("status", {})
c = {x["type"]: x for x in s.get("conditions", [])}
ready = c.get("Ready", {})
current = s.get("observedGeneration") == r["metadata"]["generation"]
deployed = (s.get("history") or [{}])[0].get("chartVersion", "-")
if current and c.get("Stalled", {}).get("status") == "True":
    print("stalled", deployed)
else:
    print(ready.get("status") if current else "Unknown", deployed)
')
    case $state in
      "True $want") echo "$name $want is Ready"; return 0 ;;
      stalled*) break ;;
    esac
    sleep 5
  done
  kubectl -n "$ns" get helmrelease "$name" -o wide
  die "Flux did not deploy $name $want"
}

wait_addons() { # <dir holding infrastructure/>
  wait_release kube-system cilium "$(release_field "$1/infrastructure/cilium/release.yaml" version)"
  wait_release cert-manager cert-manager "$(release_field "$1/infrastructure/cert-manager/release.yaml" version)"
}
