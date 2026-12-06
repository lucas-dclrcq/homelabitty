# Rendering a HelmRelease with flate

When a chart version or a HelmRelease's values change, render the
HelmRelease with this repository's values, from the repository root.

Use `kubernetes` as the path and select the HelmRelease by name and
namespace. A namespace's own directory does not render here: its
Kustomizations point at `./kubernetes/apps/...` paths of the
`home-kubernetes` GitRepository, which only the wider tree resolves, and
flate answers `no HelmRelease named "<name>" in --path`. The `kubernetes`
path also brings in `cluster-apps` from `kubernetes/flux/apps.yaml`, whose
patches set every HelmRelease's install and upgrade defaults.

With git history, diff it against the base, which flate renders from that
revision's Git objects:

```
flate diff hr <name> -n <namespace> --base origin/main --path kubernetes --no-progress -o diff
```

Without history, as in kritika's checkout, build the head alone:

```
flate build hr <name> -n <namespace> --path kubernetes --no-progress
```

A named render selects the HelmRelease and the inputs it needs. flate
does not render the other HelmReleases in the namespace, and the exit
status covers only that selection. Only a failure the change caused is a
finding on the changed line: a value the chart's schema rejects, a
template that errors on this repository's values. A failed input the
change does not touch, or a source flate failed to fetch, says nothing
about the change. A chart served by `ocharted.hoohoot.org` may fail to
fetch from outside the cluster: that is such a source, not a finding.

A render that succeeds is an offline approximation of what the cluster
applies: CRDs and Secrets are left out, Flux substitutions from
`cluster-secrets` and `cluster-user-secrets` are not resolved, and
templates that branch on Kubernetes capabilities see flate's bundled
version (`--kube-version`), not the cluster's, which `talos/` pins. Within
that, take the label values, resource names and ports the search for
dependents needs from the render rather than from a reading of the
template. When the whole output is too long, narrow a build with
`--only-kinds <kind>` or filter the rendered YAML. Where only the head
renders, what the base produced is read upstream, from konflate's comment
on the pull request, or from the names this repository already refers to.
