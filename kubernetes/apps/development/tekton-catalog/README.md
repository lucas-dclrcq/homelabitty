# Tekton catalog

Reusable CI building blocks for every project built on the cluster. Flux applies them into
`development`, where Pipelines-as-Code (PaC) runs every PipelineRun. Projects reference
them from their `.tekton/` files.

| Kind       | Name               | What it does                                                                               |
| ---------- | ------------------ | ------------------------------------------------------------------------------------------ |
| StepAction | `git-clone`        | Fetch one revision with the PaC git credentials                                            |
| StepAction | `vault-read`       | Vault Kubernetes login, KV v2 keys appended to `/tekton/home/.ci/env`                      |
| StepAction | `docker-login`     | `config.json` for a registry from the env file (`REGISTRY_USERNAME` / `REGISTRY_PASSWORD`) |
| StepAction | `install-cog`      | Static cocogitto in `/tekton/home/bin`                                                     |
| StepAction | `setup-mise`       | Installs the tools pinned in the project's `mise.toml` (cached on the cache workspace)     |
| Task       | `run-script`       | A "job": optional checkout, mise tools, Vault secrets, Docker daemon (dind), bash script   |
| Task       | `image-build-push` | `docker build` and push of several tags, or build only (`push: "false"`)                   |
| Task       | `cog-release-pr`   | Release-please on cocogitto: opens or refreshes the `chore(version): vX` pull request      |
| Task       | `release-version`  | Reads the version from a merged `chore(version): vX` commit                                |
| Task       | `forgejo-release`  | Creates the tag and the Forgejo release, with the newest changelog section                 |
| Pipeline   | `release-pr`       | `cog-release-pr`, for pushes to the base branch                                            |
| Pipeline   | `release`          | `release-version`, `run-script`, `image-build-push`, `forgejo-release`                     |

## Conventions

- **One pod per Task, steps share `/tekton/home`.** Every catalog step runs with
  `HOME=/tekton/home`, a volume shared by the steps of a Task. That is how the env file,
  the Docker config, the git credentials and `cog` pass from one step to the next. A
  project step that needs them sets the same `HOME`.
- **Secrets come from Vault, not Kubernetes Secrets.** Each project gets:
    - a ServiceAccount `tekton-<project>` in `development`
      (`kubernetes/apps/development/pipelines-as-code/`);
    - a Vault policy `ci-<project>` (`kubernetes/apps/vault/vault/policies/`), which can read
      `apps/ci/<project>/*` and `apps/ci/shared/harbor`;
    - a Kubernetes auth role `ci-<project>`, written by `just vault ci-role <project>`.

    Its PipelineRuns set `taskRunTemplate.serviceAccountName: tekton-<project>` and pass
    `vault-role: ci-<project>`. The only Kubernetes Secret is PaC's own Forgejo token.

- **Network.** Labels on a Task or Pipeline propagate to its pods. The catalog Tasks
  carry the `egress.home.arpa/{forgejo,gateway-external,internet,vault}` vocabulary.
  A project PipelineRun with inline tasks sets the same labels in its own
  `metadata.labels`.
- **No versions.** The cluster resolver serves whatever is applied, and every project
  picks a change up at once. Only add backward-compatible changes, such as a new param
  with a default. A breaking change ships as `<name>-v2` next to the old one, which is
  removed once no project uses it.

## Onboarding a project

1. In homelabitty, `kubernetes/apps/development/pipelines-as-code/app/`:
    - add `repository-<project>.yaml` and `serviceaccount-<project>.yaml`, modelled on
      sure-transaction-splitter;
    - add a cache PVC if the project wants one;
    - add the Vault policy `kubernetes/apps/vault/vault/policies/ci-<project>.hcl`.
2. Run `VAULT_TOKEN=… just vault ci-role <project>`. Put the project's own secrets under
   `apps/ci/<project>/…`.
3. Add a webhook on the Forgejo repository:
    - type Forgejo;
    - URL `http://pipelines-as-code-controller.tekton-pipelines.svc.cluster.local:8080`;
    - the `WEBHOOK_SECRET` from `apps/ci/shared/pipelines-as-code`;
    - events: Push, Pull request (opened, reopened, synchronized, label updated, closed),
      Issue comment.
4. Add `.tekton/*.yaml` to the project.

## Release flow

Release-please has no Forgejo support. The same flow is built on cocogitto, using the
project's `cog.toml`:

1. Every push to `main` that is not a release commit runs `release-pr`. If the
   conventional commits since the last tag call for a release, it does the following:
    - runs the optional `prepare-script` with the next version in `VERSION`, then
      `cog bump` on top of `main`, whose `pre_bump_hooks` stamp the version into the
      project files;
    - force-pushes the result to `release/next`;
    - opens or updates the pull request `chore(version): vX.Y.Z`, with the changelog as
      its body.
2. The pull request gets the project's normal CI.
3. **Squash-merge** it, so `main`'s head commit is `chore(version): vX.Y.Z`. That push
   runs `release` instead:
    - optional build script;
    - image pushed as `X.Y.Z`, `X.Y` and `latest`;
    - tag and Forgejo release, created last so a failed run leaves no tag behind.

The project must not set `skip_ci` in `cog.toml`, because the release commit has to
trigger CI.

```yaml
# .tekton/release-pr.yaml
apiVersion: tekton.dev/v1
kind: PipelineRun
metadata:
    name: release-pr
    annotations:
        pipelinesascode.tekton.dev/on-cel-expression: >-
            event == "push" && target_branch == "main" &&
            !body.head_commit.message.startsWith("chore(version):")
        pipelinesascode.tekton.dev/max-keep-runs: "5"
spec:
    pipelineRef:
        resolver: cluster
        params:
            - { name: kind, value: pipeline }
            - { name: name, value: release-pr }
            - { name: namespace, value: development }
    params:
        - { name: repo-url, value: "{{ repo_url }}" }
        - { name: revision, value: "{{ revision }}" }
    taskRunTemplate:
        serviceAccountName: tekton-my-project
    workspaces:
        - name: basic-auth
          secret:
              secretName: "{{ git_auth_secret }}"
```

```yaml
# .tekton/release.yaml
apiVersion: tekton.dev/v1
kind: PipelineRun
metadata:
    name: release
    annotations:
        pipelinesascode.tekton.dev/on-cel-expression: >-
            event == "push" && target_branch == "main" &&
            body.head_commit.message.startsWith("chore(version):")
spec:
    pipelineRef:
        resolver: cluster
        params:
            - { name: kind, value: pipeline }
            - { name: name, value: release }
            - { name: namespace, value: development }
    params:
        - { name: repo-url, value: "{{ repo_url }}" }
        - { name: revision, value: "{{ revision }}" }
        - { name: image, value: docker.hoohoot.org/homelab/my-project }
        - { name: vault-role, value: ci-my-project }
    taskRunTemplate:
        serviceAccountName: tekton-my-project
    workspaces:
        - name: basic-auth
          secret:
              secretName: "{{ git_auth_secret }}"
        - name: source
          volumeClaimTemplate:
              spec:
                  accessModes: [ReadWriteOnce]
                  resources:
                      requests:
                          storage: 5Gi
```

## A project's own CI

`run-script` is the usual building block. It runs the steps below in one pod, much
like a GitHub Actions job:

- checks out `url` at `revision`;
- installs `mise.toml`;
- loads `vault-paths`;
- runs `script`, with a Docker daemon available.

Chain it with `image-build-push` (`push: "false"`) to check the Dockerfile. Bind a
`cache` PVC (declared in homelabitty) for `CACHE_DIR`, which holds mise tools and
whatever the script puts there, such as `-Dmaven.repo.local=$CACHE_DIR/m2`. See
`lucasd/sure-transaction-splitter/.tekton/ci.yaml`.

```yaml
spec:
    taskRunTemplate:
        serviceAccountName: tekton-my-project
    workspaces:
        - name: source
          volumeClaimTemplate:
              spec: { accessModes: [ReadWriteOnce], resources: { requests: { storage: 5Gi } } }
        - name: basic-auth
          secret: { secretName: "{{ git_auth_secret }}" }
    pipelineSpec:
        workspaces: [{ name: source }, { name: basic-auth }]
        tasks:
            - name: test
              taskRef:
                  resolver: cluster
                  params:
                      - { name: kind, value: task }
                      - { name: name, value: run-script }
                      - { name: namespace, value: development }
              params:
                  - { name: url, value: "{{ repo_url }}" }
                  - { name: revision, value: "{{ revision }}" }
                  - { name: image, value: "ghcr.io/catthehacker/ubuntu:act-24.04" }
                  - { name: vault-role, value: ci-my-project }
                  - { name: vault-paths, value: ci/my-project/test }
                  - { name: script, value: "npm ci && npm test" }
              workspaces:
                  - { name: source, workspace: source }
                  - { name: basic-auth, workspace: basic-auth }
```

Steps can also be composed by hand in an inline `taskSpec`, with `ref: { name: git-clone }`
and the other StepActions. Each step that relies on what an earlier one left in
`/tekton/home` sets `HOME=/tekton/home`, and the PipelineRun carries the network labels
listed above.

## Checking a change

```bash
kubectl -n development get stepactions,tasks,pipelines -l app.kubernetes.io/name=tekton-catalog
```

The `tekton-catalog` Kustomization has Flux variable substitution disabled: the scripts
use shell `${VAR}` everywhere.
