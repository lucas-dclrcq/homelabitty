---
name: reviewing-pull-requests
description: Use when reviewing a pull request in this Flux repository, or checking what a change under kubernetes/ or talos/ affects. Covers how to spend the review's steps, a new app, a change to an existing app, searching what depends on a change, the repository's conventions, and what a check proves. references/rendering.md renders HelmReleases with flate; references/registry.md reads images and OCI charts with crane. A Renovate update adds the reviewing-renovate-updates skill.
---

# Reviewing pull requests in homelabitty

Flux reconciles `kubernetes/` from `main` of `hoohoot/homelabitty` on
Forgejo (`git.hoohoot.org`): a merge rolls out within minutes. App secrets
are ExternalSecrets from HashiCorp Vault (`hashicorp-vault`
ClusterSecretStore, path `apps/<namespace>/<app>`), PostgreSQL credentials
come from the CrunchyData PGO ClusterSecretStores, and cluster-level
secrets are SOPS files (`*.sops.yaml`) that cannot be read: judge key
names and mappings from the manifests.

## How to work

The review has a fixed time and a fixed number of steps. Spend them on the
change, not on the chart behind it.

Pick the sections that fit the pull request, from its title, branch and
changed paths, and use only those:

| The pull request                                  | Sections                                                                                                 |
| ------------------------------------------------- | -------------------------------------------------------------------------------------------------------- |
| adds an app (a new `kubernetes/apps/<ns>/<app>/`) | [A new app](#a-new-app), [Conventions](#this-repositorys-conventions)                                    |
| changes an existing app or component              | [A change under `kubernetes/`](#a-change-under-kubernetes), [Conventions](#this-repositorys-conventions) |
| a Renovate update, on a `renovate/` branch        | the reviewing-renovate-updates skill, then [A change under `kubernetes/`](#a-change-under-kubernetes)    |
| changes `talos/`                                  | [A change under `talos/`](#a-change-under-talos)                                                         |

[What a check proves](#what-a-check-proves) applies to every review.

The commands are `curl`, `find`, `grep`, `jq`, and this repository's
`flate`, `crane` and `gcrane`. There is no `gh`: the forge is Forgejo.
Kubernetes API, `*.lan` and `*.internal` hosts are out of reach.

- **Render, do not read templates.** For a HelmRelease, `flate build` as
  `references/rendering.md` describes is the check: a render that
  succeeds proves the values fit the chart, and its output gives the real
  names, labels, ports and routes. Read the chart's templates only to
  explain a render that failed, never to confirm what a render already
  shows, and never for a chart this repository already uses elsewhere with
  the same values.
- **One attempt per command shape.** A command that fails or prints
  nothing useful is read once, fixed once, then dropped: write in the
  summary what could not be checked. Do not run it again with its
  arguments in another order. `find` takes the path first:
  `find <dir> -type f -name '*.yaml'`.
- **An empty read means the path is wrong.** When `read_file` returns
  nothing, list the directory once (`find <dir> -maxdepth 2 -type f`) and
  read from that list; do not guess another path.
- **Search before reading.** `grep -rn <term> kubernetes/` across the
  repository answers "what else uses this" in one step; read the files it
  names, not the directories around them.
- **Upstream is for updates.** Fetch an upstream repository or chart only
  for a version that moves, or to explain a render failure, and at most
  once per dependency, narrowed to the paths that matter.
- **Stop when the change is covered.** Once each changed file has been
  checked against the sections that apply, submit. What is still open is a
  line in the summary ("not verified: …"), not more steps.

## A new app

A new app is a set of new files, so its review is a checklist against
this repository's patterns, then one render. Nothing upstream needs
reading unless the render fails.

1. **Render it.** `flate build hr <app> -n <namespace> --path kubernetes
   --no-progress`, as `references/rendering.md` describes. A render
   that succeeds closes every question about the chart's values; a
   failure on the new files is a finding, with flate's error.
2. **Compare with a sibling.** Pick one app in `kubernetes/apps/` that
   uses the same chart and a similar shape (route, database, storage),
   found with `grep -rln`, and read its `ks.yaml` and `helmrelease.yaml`.
   A difference with no reason in the pull request is worth a look; a
   difference that matches the app's needs is not.
3. **Walk the checklist**, each item against the new files:
    - **registration:** `./<app>/ks.yaml` is listed in
      `kubernetes/apps/<namespace>/kustomization.yaml`;
    - **`ks.yaml`:** `targetNamespace`, `commonMetadata` label
      `app.kubernetes.io/name`, `path` pointing at the new `app/`
      directory, `sourceRef` `home-kubernetes`, `postBuild.substitute.APP`,
      and a `dependsOn` for what it needs: `external-secrets-stores` for
      an ExternalSecret, the PGO cluster for a database, `envoy-gateway`
      for a route;
    - **chart source:** an `OCIRepository` named like the HelmRelease,
      never a `HelmRepository` (a classic Helm repository goes through
      ocharted, as `.agents/rules/ocharted-charts.md` says), with a pinned
      tag;
    - **image:** when pinned as `<tag>@sha256:…`, `crane digest` on the
      tag should give that digest, as `references/registry.md` describes.
      A tag without a digest is not a finding, Renovate pins it, but a
      `latest`-style tag without one is: it changes under the app;
    - **secrets:** credentials from Vault through an ExternalSecret whose
      `target.name` the HelmRelease's `envFrom`/`secretKeyRef` uses, never
      a plain or SOPS Secret; non-secret values written out, not
      substituted;
    - **network:** the pod labels match what the app does, from the table
      in `kubernetes/apps/kube-system/cilium/netpols/README.md`: a route
      on `external` needs `ingress.home.arpa/gateway-external: allow` (on
      `internal`, `gateway-internal`), a ServiceMonitor needs
      `ingress.home.arpa/prometheus: allow`, a database needs
      `egress.home.arpa/postgres: allow`, internet access an `egress`
      label. A missing label leaves the app unreachable or cut off;
    - **route:** `parentRefs` names `internal` or `external` in `network`,
      a hostname under `hoohoot.org`, and a backend port the render shows
      on the Service;
    - **auth:** an app on `external` without its own login has an
      Authentik application, a `PocketIDOIDCClient`, or the
      `security-policy/pocket-id` component;
    - **storage:** persistent data uses the `kopiur` component, whose PVC
      is named `${APP}` and sized by `KOPIUR_CAPACITY`, and the HelmRelease
      mounts it with `existingClaim` set to that name (written out, or
      `"{{ .Release.Name }}"`). One component per Flux
      Kustomization: a backing service is its own Kustomization in the
      same `ks.yaml`, with `dependsOn`, not a second controller in the
      app's pod;
    - **runtime:** resources requests set, probes on a port the container
      listens on, and a security context in line with the sibling.

Report each item that fails as a finding on its line. Items that pass go
in what the review checked, in one line each, with the file that proves
them.

## A change under `kubernetes/`

When a chart version or a HelmRelease's values change, render the
HelmRelease as `references/rendering.md` describes. konflate
(`konflate.hoohoot.org`) also posts a status check and a comment with the
whole cluster's rendered diff on the pull request; the review's own render
covers only the HelmRelease it names.

### Exposure here

The question is not whether this repository sets the old thing but whether
anything here depends on it. Search `kubernetes/` for:

- **a label key or value**: whatever selects on it, such as `matchLabels`
  and `selector` fields of ServiceMonitors, PodMonitors, disruption
  budgets, `CiliumNetworkPolicy` and `CiliumClusterwideNetworkPolicy`
  endpoint selectors, Envoy `SecurityPolicy` target refs, and label
  matchers in PromQL rules and dashboards. Network access here is a
  cluster-wide default-deny baseline opened by pod labels such as
  `ingress.home.arpa/gateway-external: allow` and
  `egress.home.arpa/postgres: allow`: a chart that stops putting
  `podLabels` on its pods, or a new port or egress target, is cut off;
- **a resource name**: whatever refers to it, such as HTTPRoute
  `backendRefs` and `parentRefs`, cross-namespace DNS
  (`<name>.<namespace>.svc.cluster.local`), Secret and ConfigMap names in
  `envFrom`, `existingSecret` and ExternalSecret `target.name`, PVCs
  named `${APP}` by the `kopiur` component, and Flux `dependsOn` and
  `healthChecks` in `ks.yaml` files;
- **a value, flag or CRD field**: the HelmRelease `values`, `valuesFrom`,
  `postRenderers`, kustomize patches, including the HelmRelease defaults
  that `cluster-apps` in `kubernetes/flux/apps.yaml` patches into every
  HelmRelease (`crds: CreateReplace` on install and upgrade, the retry and
  remediation strategies, `cleanupOnFail`), and the custom resources other
  apps create from the dependency's CRDs (`apiVersion: <group>`);
- **a substituted variable**: `${APP}` and the secret values Flux
  substitutes from `cluster-secrets` and `cluster-user-secrets`; a
  `$`-prefixed string a chart now expects literally needs the
  `substitution.flux.home.arpa/disabled` label or escaping.

An app configured through its own UI keeps that configuration on its
volume, not in git, so a search of this repository proves nothing about
it: an affected integration or setting there is one the review could not
verify.

Before prescribing a rename or a new value, confirm it from a render with
the new value, or from the chart's template at the new tag
(`curl -s https://raw.githubusercontent.com/<owner>/<repo>/<tag>/<path>`).
Without that, make it a check to do after the merge rather than an edit; a
wrong edit that gets applied is worse than none.

A finding anchors to the changed line in the diff; name the dependent
file and line in its explanation.

## This repository's conventions

A change that is not an update is also checked against the conventions in
`AGENTS.md`: chart sources are `OCIRepository` resources, never
`HelmRepository`; app credentials come from Vault through an
ExternalSecret, never a plain or SOPS Secret; domains and other non-secret
values are written out, not substituted; a backing service is its own Flux
Kustomization in the same `ks.yaml` with `dependsOn`, not a second
controller in the app's pod; a new app's `ks.yaml` is listed in its
namespace's `kustomization.yaml`; and documentation, comments and commit messages are in English.

## A change under `talos/`

Node configs are minijinja templates layered by `talos/mod.just`. The
Talos version is the installer image tag in `talos/cluster.yaml.j2`, the
Kubernetes version the `kubelet` image there and the control-plane
images in `talos/controlplane.yaml.j2`, and the system extensions are in
`talos/schematic.yaml.j2`. A merge does not apply them: nodes take them
only through `just talos apply-node` or an upgrade, so say what the
change needs done by hand, and whether the Kubernetes and Talos versions
it moves are supported together, from the Talos support matrix.

## What a check proves

- Write an inference out, and only one the evidence carries. A render of
  the new chart that succeeded proves the tag exists and the values fit
  its schema. A default the release changes to a value this repository
  already sets explicitly changes nothing here; a prerequisite that comes
  with it, such as a kernel or Kubernetes version, is checked on its own.
- A version requirement is checked against the version this repository
  targets, read from where it pins it: Kubernetes and Talos in `talos/`
  as above, Flux in the `flux-manifests` OCIRepository tag in
  `kubernetes/flux/config/flux.yaml`. A target in git is not proof that
  a rollout reached every node: say that the line rests on the target.
- Put the evidence in the claim: the value found and the file it came
  from, or the source that says so. "`auth.enabled: true` already set in
  the HelmRelease values" carries its proof; "auth checked" does not.
- What the repository cannot show is not a check: say what could not be
  verified and what to look at after the merge.

## In kritika

kritika's confidence scorer judges the review by its checked lines and the
sources it lists. It has the description and the diff but no tools: it
never sees the commands the review ran or what they printed, so every
checked line names its evidence.

kritika's checkout has no git history, so only the head renders, as
`references/rendering.md` says. Its runner reaches the internet but not
`*.lan` or `*.internal` hosts, nor the cluster's API: the live state of a
release is not something it can check.
