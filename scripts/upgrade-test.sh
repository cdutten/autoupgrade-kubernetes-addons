#!/usr/bin/env bash
# upgrade-test.sh <base-dir> <head-dir>
# Installs the add-ons from <base-dir>, upgrades to <head-dir>, tests both sides.
# KEEP=1 leaves the cluster running for debugging.
source "$(dirname "$0")/lib.sh"
base=$(cd "$1" && pwd) head=$(cd "$2" && pwd)
cluster=${CLUSTER:-addon-test}
max_failed=${MAX_FAILED_REQUESTS:-5}

# Own kubeconfig, so your current kubectl context is never touched.
export KUBECONFIG="$ROOT/.kube/$cluster"
mkdir -p "$ROOT/.kube"

python3 "$ROOT/scripts/check-version-steps.py" "$base" "$head" || die "unsafe version step"

if kind get clusters 2>/dev/null | grep -qx "$cluster"; then
  die "cluster $cluster already exists. Delete it: kind delete cluster --name $cluster"
fi

finish() {
  local rc=$?
  if [ $rc -ne 0 ]; then
    log "Diagnostics"
    kubectl get helmrelease -A || true
    kubectl get pods -A || true
  fi
  [ "${KEEP:-}" = 1 ] || kind delete cluster --name "$cluster" --kubeconfig "$KUBECONFIG"
}
trap finish EXIT

"$ROOT/scripts/bootstrap.sh" "$cluster" "$base"

log "BEFORE: current versions"
kubectl apply -k "$base/infrastructure"
wait_addons "$base"
kubectl apply -f "$ROOT/apps/smoke/app.yaml"
retry_issuer() { for _ in $(seq 1 24); do kubectl apply -f "$ROOT/apps/smoke/issuer.yaml" && return; sleep 5; done; return 1; }
retry_issuer
"$ROOT/scripts/smoke-test.sh"

failures() { kubectl -n smoke logs client | grep -c FAIL || true; }
before=$(failures)

log "UPGRADE: new versions"
kubectl apply -k "$head/infrastructure"
wait_addons "$head"
kubectl -n kube-system rollout status ds/cilium --timeout=5m

dropped=$(($(failures) - before))
echo "requests dropped during upgrade: $dropped (limit $max_failed)"
[ "$dropped" -le "$max_failed" ] || die "too much disruption during the upgrade"

log "AFTER: new versions"
"$ROOT/scripts/smoke-test.sh"
log "PASS: this upgrade is safe as far as these tests can tell"
