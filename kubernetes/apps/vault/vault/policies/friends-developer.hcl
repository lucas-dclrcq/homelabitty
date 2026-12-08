path "apps/data/friends/*" {
  capabilities = ["create", "read", "update", "patch", "delete"]
}

path "apps/metadata/friends/*" {
  capabilities = ["read", "list", "delete"]
}

path "apps/delete/friends/*" {
  capabilities = ["update"]
}

path "apps/undelete/friends/*" {
  capabilities = ["update"]
}

path "apps/subkeys/friends/*" {
  capabilities = ["read"]
}
