#!/usr/bin/env bash
# A second kind cluster that plays "production" and follows main on GitHub.
source "$(dirname "$0")/lib.sh"
export KUBECONFIG="$ROOT/.kube/addon-prod"
mkdir -p "$ROOT/.kube"
"$ROOT/scripts/bootstrap.sh" addon-prod "$ROOT"
kubectl apply -f "$ROOT/clusters/prod/sync.yaml"
kubectl -n flux-system wait kustomization/addons --for=condition=Ready --timeout=10m
wait_addons "$ROOT"
log "Done. Use: export KUBECONFIG=$KUBECONFIG"
