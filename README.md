# Auto-upgrading Kubernetes add-ons

Cilium and cert-manager stay up to date, and an upgrade is merged only after it
has worked on a throwaway cluster.

    Renovate -> pull request -> upgrade-test on kind -> merge -> Flux applies it

## Layout

| Path | What it is |
|---|---|
| `infrastructure/` | Pinned add-on versions, as Flux `HelmRelease`s. The only thing Renovate changes. |
| `apps/smoke/` | Stand-ins for your apps: a Service, a NetworkPolicy, a Certificate. |
| `scripts/upgrade-test.sh` | The gate: install old, test, upgrade to new, test again. |
| `.github/workflows/` | Runs the gate on every pull request. |
| `renovate.json` | When to open pull requests, and which merge on their own. |
| `clusters/prod/` | Makes a cluster follow `main`. |

## Try it locally

Needs Docker, kind, kubectl, Helm and Python with PyYAML. The scripts use their
own kubeconfig in `.kube/`, so your current context is not touched.

If cluster creation fails at `wait-control-plane`, especially with other kind
clusters running, raise the inotify limit (lasts until reboot):

```bash
sudo sysctl fs.inotify.max_user_instances=512
```

A safe upgrade (copy the manifests, raise the versions, compare):

```bash
mkdir -p /tmp/next && cp -r infrastructure /tmp/next/
```

Edit the versions under `/tmp/next/infrastructure`, then:

```bash
scripts/upgrade-test.sh . /tmp/next
```

A broken one. Helm and Flux report success and every pod is healthy, but
NetworkPolicy is no longer enforced. The script must end in `FAIL`:

```bash
scripts/demo-broken.sh
```

## What merges by itself

| Update | cert-manager | Cilium |
|---|---|---|
| Patch | yes | yes |
| Minor | yes | you review |
| Major | you tick it on the Renovate dashboard, then review | same |

Releases must be 3 days old before a pull request is opened. A version check
rejects downgrades and skipped minors.

## GitHub setup

1. Push the repository.
2. Settings -> General: enable **Allow auto-merge**.
3. Protect `main` and require the `upgrade-test` check. **Do this before step 4.**
   Without a required check, auto-merge does not wait for the test.
   (Free private repositories cannot require checks.)
4. Install the [Renovate app](https://github.com/apps/renovate) on this repository only.
5. Start the "production" cluster: `scripts/prod-up.sh`

## Limits

- Rollback is best effort. Helm does not reliably undo CRD migrations, and a
  broken Cilium can stop Flux itself. The test before merging is the protection.
- kind is not your cluster: cloud networking, kernel, load and your own
  configuration are not tested.
- The gate only knows what `scripts/smoke-test.sh` checks. Add a check for
  anything your apps depend on (ingress, egress policies, ACME issuers, ...).
- Upgrading Kubernetes, Flux and the kind node image is manual.
- `upgradeCompatibility` in the Cilium values stays at the first installed minor.
- Flux is not alerting yet. Add a `Provider` and `Alert` to hear about failed
  upgrades on the real cluster.
