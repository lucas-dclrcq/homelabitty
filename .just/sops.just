set quiet
set shell := ['bash', '-eu', '-o', 'pipefail', '-c']

kubernetes_dir := justfile_dir() + '/kubernetes'
age_file := justfile_dir() + '/age.key'
sops_config := justfile_dir() + '/.sops.yaml'

[private]
default:
    just --list sops

[doc('Generate the Age key used by Sops, if missing')]
age-keygen:
    if [[ -f "{{ age_file }}" ]]; then \
        just log info "Age key already exists" "file" "{{ age_file }}"; \
    else \
        age-keygen --output "{{ age_file }}"; \
    fi

[doc('Encrypt every unencrypted *.sops.* file under kubernetes/')]
encrypt:
    test -f "{{ sops_config }}" || just log fatal "Missing Sops config" "file" "{{ sops_config }}"
    test -f "{{ age_file }}" || just log fatal "Missing Age key" "file" "{{ age_file }}"
    find "{{ kubernetes_dir }}" -type f -name "*.sops.*" | while IFS= read -r file; do \
        if grep -q "ENC\[AES256_GCM" "${file}"; then continue; fi; \
        just log info "Encrypting" "file" "${file}"; \
        SOPS_AGE_KEY_FILE="{{ age_file }}" sops --encrypt --in-place "${file}"; \
    done
