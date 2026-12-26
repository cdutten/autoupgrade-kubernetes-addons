#!/usr/bin/env bash
# bootstrap.sh <cluster-name> <dir holding infrastructure/>
# Creates a kind cluster with Cilium, Flux and the add-ons at the versions in <dir>.
source "$(dirname "$0")/lib.sh"
cluster=$1 dir=$2

log "Creating kind cluster $cluster"
kind create cluster --name "$cluster" --config "$ROOT/kind/cluster.yaml" --kubeconfig "$KUBECONFIG"

# Flux pods need a network, so Cilium goes in with Helm first and Flux adopts it.
log "Installing Cilium"
values=$(mktemp)
release_field "$dir/infrastructure/cilium/release.yaml" values > "$values"
helm install cilium cilium --repo https://helm.cilium.io -n kube-system \
  --version "$(release_field "$dir/infrastructure/cilium/release.yaml" version)" \
  -f "$values" --wait --timeout 8m
rm -f "$values"

log "Installing Flux $FLUX_VERSION"
kubectl apply -f "https://github.com/fluxcd/flux2/releases/download/$FLUX_VERSION/install.yaml" >/dev/null
kubectl -n flux-system wait deploy --all --for=condition=Available --timeout=5m
