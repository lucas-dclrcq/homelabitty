# Vault

## Runbooks

### Unseal

```bash
./scripts/unseal cluster-keys.json
```

### Restore from backup

1. Bring Vault cluster back online
2. Copy last snap file to PVC and restore : `vault operator raft snapshot restore -force backup.snap`
3. Unseal : `./scripts/unseal cluster-keys.json`

Source : [https://developer.hashicorp.com/vault/tutorials/standard-procedures/sop-restore](https://developer.hashicorp.com/vault/tutorials/standard-procedures/sop-restore)

### SSO access

OIDC logins go through Pocket ID. Vault reads the `groups` claim and maps Pocket ID groups to policies stored in [`policies/`](./policies):

| Pocket ID group | Vault policy        | Access                   |
| --------------- | ------------------- | ------------------------ |
| `admins`        | `admin`             | Everything               |
| `developers`    | `friends-developer` | KV `apps/friends/*` only |

Apply or update the policies, the OIDC role and the group mappings with a privileged token:

```bash
VAULT_TOKEN=<token> just vault oidc-access
```
