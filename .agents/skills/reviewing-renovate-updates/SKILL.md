---
name: reviewing-renovate-updates
description: Use when reviewing a Renovate update (a renovate/ branch) in this Flux repository. Covers reading the update, finding a dependency's upstream (including charts proxied through ocharted), breaking changes, images a chart moves without a diff line, and Renovate's rules here. Works with reviewing-pull-requests, which holds the budget, rendering and the search for dependents.
---

# Reviewing a Renovate update in homelabitty

Judge whether the update is safe to merge: what changed upstream between
the old and new versions, and whether anything in this repository depends
on it. Start from the reviewing-pull-requests skill's "How to work": its
budget applies here too, and its "A change under `kubernetes/`" covers the
render and the search for dependents that every update under `kubernetes/`
needs.

## The update

Take from the title, body, labels and diff: the package and its datasource
(container image, Helm chart as an `OCIRepository`, Forgejo/GitHub Action,
mise tool, Grafana dashboard, Talos factory image, Renovate preset, an
annotated `# renovate:` dependency), the old and new version or digest,
the update type from the `type/*` label, and the changed files, which are
the call sites that consume the dependency.

Renovate's body carries a collapsed **Release Notes** section with upstream
excerpts. Read it first. Go upstream when it is missing, truncated or
ambiguous, and always for a major update or a jump over several versions:
read every intermediate release, breaking changes land in the middle.

## Reading upstream

The pull request lives on Forgejo, so the runner has no `gh`. Read GitHub
with `curl` and `jq`, anonymously, and keep each request to what the
question needs:

- one release's notes:
  `curl -s https://api.github.com/repos/<owner>/<repo>/releases/tags/<tag> | jq -r .body`
- the releases between two versions:
  `curl -s "https://api.github.com/repos/<owner>/<repo>/releases?per_page=30" | jq -r '.[] | "## \(.tag_name)\n\(.body)"'`
- a file at a tag: `curl -s https://raw.githubusercontent.com/<owner>/<repo>/<tag>/<path>`
- an issue or pull request a note cites ("see #2785"):
  `curl -s https://api.github.com/repos/<owner>/<repo>/issues/<n> | jq '{title, body, pull_request}'`;
  an issue is taken to the merged PR that closed it, which says what
  changed and in what scope, where the issue and the note may not.

Use `fetch_repo` only when the answer needs several files or a diff
between the two tags: name the tag and narrow it to the paths that matter
(`charts/<chart>`, `CHANGELOG.md`). One fetch per dependency is enough;
search the fetched tree with `grep -rn` rather than listing it.

An image or an OCI chart is read from its registry with `crane` or
`fetch_oci`, as the reviewing-pull-requests skill's
`references/registry.md` describes.

## Finding the upstream

- An image at `<registry>/<owner>/<repo>` usually comes from `<owner>/<repo>`
  on GitHub; otherwise the body or the image's
  `org.opencontainers.image.source` label names the source. Images on
  `docker.hoohoot.org` (Harbor) are built or mirrored here; their source
  is not on a public registry.
- An image update is checked against the image itself: read the pinned
  digest's config. Its version and revision labels show what it was built
  from, to compare with the release reviewed here.
- A chart's source is the app's `ocirepository.yaml`, which the
  HelmRelease points at with `spec.chartRef` (`kind: OCIRepository`, same
  name as the release): its `spec.url` is the registry path and
  `spec.ref.tag` the version. The update's diff is in that file, not in
  `helmrelease.yaml`.
    - A path under an owner (`oci://ghcr.io/<owner>/...`, `oci://quay.io/<owner>/...`)
      is that owner's chart on GitHub, where `Chart.yaml`'s `sources` or
      `home` confirms the repository; `crane config` on the chart's tag
      prints them without a fetch.
    - Most apps use the bjw-s `app-template` chart
      (`oci://ghcr.io/bjw-s-labs/helm/app-template`); its releases are
      `app-template-<version>` in `bjw-s-labs/helm-charts`, and a major
      one usually renames values that every app here sets.
    - A path under `oci://ocharted.hoohoot.org/<host>/<path>/<chart>` is
      this cluster's ocharted proxy of a classic Helm repository at
      `https://<host>/<path>`. The proxy is behind basic auth from outside
      the cluster, so read the upstream directly: `curl -s
      https://<host>/<path>/index.yaml` lists every version with its
      `appVersion`, `sources` and `home`, which name the project whose
      changelog and releases to read.
    - Chart version and app version differ: read the chart's changelog,
      and the application's too when `appVersion` moved.
- A repository that publishes many charts prefixes its release tags with
  the chart name (`<chart>-1.2.3`, not `v1.2.3`). When a release is not
  found, list the tags with `fetch_repo` and look for the chart name.
- A digest-only update moved no version: say whether the tag was rebuilt
  (a security rebuild or a `latest`-style pin), and from what: compare the
  old and new digests' `created` and `revision`. `.renovaterc.json5` asks
  Renovate to pin images under `kubernetes/` by digest (ocharted excepted),
  so a pinning PR, which adds `@sha256:` to tags without moving them,
  is the same image and needs only the digest checked.

## What breaks

Flag in each release: `BREAKING CHANGE`, `⚠` or `!:` markers; removed or
renamed Helm values, CRD fields, environment variables and flags; a
required Kubernetes, Flux, Talos or kernel version; one-way schema or
data migrations (a PostgreSQL major, an app that migrates its database on
start); changed defaults (authentication, storage class, ports, probes,
security context, `runAsUser`); deprecations that became errors; new
required keys with no default; and label values that changed while the
key stayed, or resource names that dropped or gained a prefix, which break
anything selecting on the old value while a search for the key still
matches.

Minor and patch updates carry breaking changes too. "Chart name prefix
removed" is ambiguous between label values and resource names: settle it
from the render, or from the upstream PR, not the sentence.

An update also moves images that appear nowhere in the diff: a chart or
operator that changes its default images, or stops setting them and
leaves them to another operator's built-in defaults. Name each such image
with its old and new version, read from the chart's `values.yaml` at both
tags. Nothing here pins them, so Renovate never raises them and the review
is the only place they show. A version a chart sets by default, such as
the image of a workload its operator manages (Rook Ceph, CrunchyData PGO,
Cilium, cert-manager), is the default in the chart's `values.yaml` at the
new tag unless the HelmRelease values pin it.

A breaking change that touches nothing here is not a finding: one sentence
in the take, with the search that came up empty, is enough.

## What's new, for the take

The take tells the reader what is worth knowing about the release, not
only whether it is safe. After the verdict, give a short list of what is
of notice in the changelog between the old and new versions, across every
intermediate release:

- breaking changes and upgrade notes, each with whether it touches this
  repository;
- new features or options this repository could use, naming the app's
  file where it would go;
- notable fixes, especially for a bug, a crash or a CVE that affects how
  the app runs here;
- deprecations that will become errors in a later release;
- images a chart moves without a diff line, as "What breaks" says.

Leave out dependency bumps, CI, docs, refactors and translation updates.
One line per item, each with the version it landed in and a link to the
release or pull request. A digest or pinning update with no upstream
release says so in one line instead of the list. When the changelog has
nothing of notice, say that, so the reader knows it was read.

## Renovate's rules

`.renovaterc.json5` is the source for how Renovate treats this update,
with the shared `home-operations/renovate-presets` it extends and the
local overrides in `.renovate/overrides.json5`:

- its `automerge` rules say whether the PR merges on its own (digests of
  `home-operations` images and charts, minor and patch of
  `kube-prometheus-stack`, GitHub Actions, Grafana dashboards, Renovate
  presets), in which case the review is the last look before the merge;
- its `groupName` rules (flux-operator, kubernetes, mise tools, rook-ceph,
  talos, tdarr) say which PRs move several packages at once, each of
  which the review covers;
- its `type/*` labels and the shared preset's `!` on a major update should
  agree with the title, and drift between them is worth a note;
- a package disabled or scheduled in `.renovate/overrides.json5` says why
  in its `description`: an update that contradicts it is worth a note.

## For the confidence scorer

kritika's confidence scorer has the description and the diff but no
tools, and a release-note entry that no checked line covers lowers its
score. Give every entry under the release notes' breaking changes and
upgrade notes, and every step the upgrade guide names, a checked line of
its own, including one that touches nothing here: name the entry, then
why it does not apply or what it changes.
