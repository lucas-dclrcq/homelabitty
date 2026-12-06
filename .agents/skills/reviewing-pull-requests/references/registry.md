# Reading a registry with crane

When `crane` is available, use it rather than `curl` for a container image
or an OCI chart. It reads public registries anonymously and prints JSON.

- `crane ls <registry>/<repo>` lists tags. `sha256-…` tags are signatures
  and attestations, not versions.
- `crane digest <image>:<tag>` resolves a tag to its digest. An image
  pinned here as `<tag>@sha256:<digest>` should carry the digest the new
  tag resolves to.
- `crane manifest <image>:<tag>` shows a multi-platform image's platforms.
  The cluster's nodes are all `linux/amd64`; a new tag without it is a
  finding.
- `crane config --platform linux/amd64 <image>@<digest>` shows when the
  image was built (`created`) and its labels:
  `org.opencontainers.image.source` names the upstream project, and
  `org.opencontainers.image.revision` the commit the image was built from.
  On `ghcr.io/home-operations/*` images that is a
  `home-operations/containers` commit, not the app's: its diff says why a
  digest-only update was rebuilt.
- `crane config <chart>:<version>` on an OCI chart prints its
  `Chart.yaml` as JSON: `version`, `appVersion` and `sources`, at the old
  and the new tag.

Two registries here are not anonymous:

- `ocharted.hoohoot.org` proxies classic Helm repositories and asks for
  basic auth from outside the cluster. Read the proxied repository
  itself: `oci://ocharted.hoohoot.org/<host>/<path>/<chart>` is
  `https://<host>/<path>/index.yaml`, whose `entries.<chart>` list each
  version with its `appVersion`, `sources`, `created` and `digest`.
- `docker.hoohoot.org` is the cluster's Harbor. An image there that
  `crane` cannot read is not a finding; say the image could not be
  inspected.
