set quiet
set shell := ['bash', '-eu', '-o', 'pipefail', '-c']

kubernetes_dir := justfile_dir() + '/kubernetes'
kubeconfig := justfile_dir() + '/kubeconfig'
age_file := justfile_dir() + '/age.key'
deploy_key_file := kubernetes_dir + '/bootstrap/flux/github-deploy-key.sops.yaml'

[private]
default:
    just --list flux

[doc('Push the GitHub mirror deploy key into flux-system')]
deploy-key: (require kubeconfig) (require age_file) (require deploy_key_file)
    kubectl --kubeconfig "{{ kubeconfig }}" create namespace flux-system --dry-run=client -o yaml \
        | kubectl --kubeconfig "{{ kubeconfig }}" apply --server-side --filename -
    SOPS_AGE_KEY_FILE="{{ age_file }}" sops --decrypt "{{ deploy_key_file }}" \
        | kubectl --kubeconfig "{{ kubeconfig }}" apply --server-side --filename -

[doc('Bootstrap Flux into the cluster, sourcing from the GitHub mirror')]
bootstrap: (require kubeconfig) (require age_file)
    kubectl --kubeconfig "{{ kubeconfig }}" apply --server-side --kustomize "{{ kubernetes_dir }}/bootstrap/flux"
    if kubectl --kubeconfig "{{ kubeconfig }}" -n flux-system get secret sops-age &>/dev/null; then \
        just log info "sops-age secret already exists, skipping creation"; \
    else \
        kubectl --kubeconfig "{{ kubeconfig }}" -n flux-system create secret generic sops-age --from-file=age.agekey="{{ age_file }}"; \
    fi
    kubectl --kubeconfig "{{ kubeconfig }}" apply --server-side --kustomize "{{ kubernetes_dir }}/bootstrap/flux-source"

[doc('Break-glass: point the Flux cluster source at the GitHub mirror and pin it there')]
source-github: (require kubeconfig)
    kubectl kustomize "{{ kubernetes_dir }}/bootstrap/flux-source" \
        | yq 'select(.kind == "GitRepository")' \
        | kubectl --kubeconfig "{{ kubeconfig }}" apply --server-side --force-conflicts --filename -
    flux --kubeconfig "{{ kubeconfig }}" reconcile --namespace flux-system source git home-kubernetes

[doc('Hand the Flux cluster source back to Forgejo once it serves the repo')]
source-forgejo: (require kubeconfig)
    kubectl --kubeconfig "{{ kubeconfig }}" --namespace flux-system annotate gitrepository home-kubernetes kustomize.toolkit.fluxcd.io/reconcile-
    flux --kubeconfig "{{ kubeconfig }}" reconcile --namespace flux-system kustomization cluster --with-source
    flux --kubeconfig "{{ kubeconfig }}" reconcile --namespace flux-system source git home-kubernetes

[doc('Force Flux to pull the latest commit and reconcile the cluster')]
reconcile: (require kubeconfig)
    flux --kubeconfig "{{ kubeconfig }}" reconcile --namespace flux-system kustomization cluster --with-source

[private]
require file:
    test -f "{{ file }}" || just log fatal "Missing required file" "file" "{{ file }}"
