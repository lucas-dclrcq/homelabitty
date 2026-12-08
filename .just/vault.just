set quiet
set shell := ['bash', '-euo', 'pipefail', '-c']

policies_dir := justfile_dir() + '/kubernetes/apps/vault/vault/policies'
oidc_mount := 'oidc'

export VAULT_ADDR := env('VAULT_ADDR', 'https://vault.hoohoot.xyz')

[private]
default:
    just --list vault

[doc('Write the ACL policies stored in kubernetes/apps/vault/vault/policies')]
policies:
    vault token lookup >/dev/null || just log fatal "No valid Vault token, export VAULT_TOKEN with a privileged token"
    for file in "{{ policies_dir }}"/*.hcl; do \
        name="$(basename "${file}" .hcl)"; \
        just log info "Writing policy" "name" "${name}"; \
        vault policy write "${name}" "${file}"; \
    done

[doc('Map Pocket ID groups to Vault policies for OIDC logins (admins: everything, developers: apps/friends/*)')]
oidc-access: policies
    accessor="$(vault auth list -format=json | jq -er '."{{ oidc_mount }}/".accessor')"; \
    role="$(vault read -field=default_role auth/{{ oidc_mount }}/config)"; \
    just log info "Updating OIDC role" "role" "${role}"; \
    jq -n '{ \
        groups_claim: "groups", \
        oidc_scopes: ["profile", "email", "groups"], \
        bound_claims: { groups: ["admins", "developers"] }, \
        token_policies: ["default"] \
    }' | vault write "auth/{{ oidc_mount }}/role/${role}" -; \
    for mapping in admins:admin developers:friends-developer; do \
        group="${mapping%%:*}"; policy="${mapping##*:}"; \
        just log info "Mapping group" "group" "${group}" "policy" "${policy}"; \
        group_id="$(vault write -format=json identity/lookup/group alias_name="${group}" alias_mount_accessor="${accessor}" | jq -r '.data.id // empty')"; \
        if [[ -n "${group_id}" ]]; then \
            just log info "Reusing group bound to the alias" "group_id" "${group_id}"; \
            vault write "identity/group/id/${group_id}" policies="${policy}" >/dev/null; \
        else \
            vault write "identity/group/name/oidc-${group}" type=external policies="${policy}" >/dev/null; \
            group_id="$(vault read -field=id "identity/group/name/oidc-${group}")"; \
            vault write identity/group-alias name="${group}" mount_accessor="${accessor}" canonical_id="${group_id}" >/dev/null; \
        fi; \
    done
