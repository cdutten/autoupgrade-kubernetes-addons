#!/usr/bin/env bash
# Does what the apps rely on still work? Run against the current KUBECONFIG.
source "$(dirname "$0")/lib.sh"

log "Smoke tests"
# New pods must get a network from whatever Cilium version is running now.
kubectl -n smoke rollout restart deploy/web >/dev/null
kubectl -n smoke rollout status deploy/web --timeout=3m
kubectl -n smoke wait pod/client pod/intruder --for=condition=Ready --timeout=2m >/dev/null

retry() { for _ in $(seq 1 10); do "$@" && return 0; sleep 3; done; return 1; }

retry kubectl -n smoke exec client -- wget -q -T 3 -O /dev/null http://web \
  || die "client cannot reach web through the Service"
echo "ok  client reaches web"

kubectl -n smoke exec intruder -- nslookup web.smoke.svc.cluster.local >/dev/null \
  || die "DNS is broken"
echo "ok  DNS resolves"

blocked() { ! kubectl -n smoke exec intruder -- wget -q -T 3 -O /dev/null http://web 2>/dev/null; }
retry blocked || die "intruder reached web: NetworkPolicy is not enforced"
echo "ok  NetworkPolicy blocks intruder"

kubectl -n smoke wait certificate/existing --for=condition=Ready --timeout=2m >/dev/null \
  || die "existing certificate is not Ready"
echo "ok  existing certificate is Ready"

name=fresh-$(date +%s)
retry kubectl apply -f - >/dev/null <<YAML || die "cannot create a Certificate (webhook broken?)"
apiVersion: cert-manager.io/v1
kind: Certificate
metadata: {name: $name, namespace: smoke}
spec:
  secretName: $name-tls
  dnsNames: [$name.smoke.svc]
  issuerRef: {name: selfsigned}
YAML
kubectl -n smoke wait "certificate/$name" --for=condition=Ready --timeout=2m >/dev/null \
  || die "new certificate was not issued"
echo "ok  new certificate is issued"
