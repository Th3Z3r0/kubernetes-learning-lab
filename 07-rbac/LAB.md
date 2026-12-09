# Lesson 07 Lab — Prove least privilege with real requests

## 1. Confirm you are on the lab

Use a **separate, disposable, local kind cluster**, with `kind`, Docker, `kubectl` and `jq` installed. Do not run this against production or any port forwarded to another cluster. The runner requires a single selected loopback HTTPS API with a CA; this is a guardrail, not proof of cluster identity. Use a newly exported dedicated kubeconfig and keep the reference Lesson 06 cluster and default kubeconfig untouched. Do not run setup with a pre-existing cluster of the same name.

```bash
(
  set -e
  if kind get clusters | grep -Fxq lesson07-rbac; then
    echo 'Refusing to reuse an existing cluster of this name' >&2
    exit 1
  fi
  LAB_DIR="$(mktemp -d)"
  chmod 700 "$LAB_DIR"
  if ! kind create cluster --name lesson07-rbac --kubeconfig "$LAB_DIR/config"; then
    echo "Cluster creation failed; inspect the new lab before retrying." >&2
    exit 1
  fi
  trap 'kind delete cluster --name lesson07-rbac && rm -rf -- "$LAB_DIR"' EXIT
  kubectl --kubeconfig "$LAB_DIR/config" --context kind-lesson07-rbac get nodes
  bash 07-rbac/scripts/test-rbac.sh "$LAB_DIR/config" kind-lesson07-rbac
)
```

A minimal isolated API-only control plane may alternatively run this same runner under the explicit context `lesson07-local`, provided namespace reconciliation and ServiceAccount token issuance are enabled. No workloads, CNI or storage are needed for the authorization checks; that does not make it equivalent to the full Lesson 00 environment.

## 2. Compare predictions with observations

The runner creates two empty namespaces, a synthetic Secret, two ConfigMaps, one ServiceAccount, one Role and one RoleBinding. It aborts if either fixture namespace already exists. The admin sets up and removes fixtures; all test requests use only the test account's token.

| Request | Expected |
|---|---|
| Get the local ConfigMap before adding the RoleBinding | 403 for the test account |
| Get the same ConfigMap after adding the RoleBinding | Expected fixture value |
| List ConfigMaps in the bound namespace | Includes the fixture |
| Get the synthetic Secret in the bound namespace | 403 for the test account |
| Get the identically named ConfigMap in the other namespace | 403 for the test account |
| Patch the local ConfigMap with server-side dry run | 403 for the test account; nothing persisted |

Explain why a Role on its own does not grant the account access. Then name the smallest rule you would change if the application needed to read exactly one named ConfigMap instead of listing all of them.

## 3. Troubleshooting and end state

- **401:** Check that TokenRequest is available, the issuer/audience is correct, and the token has not expired. Do not print the token.
- **Unexpected allow:** Inspect RoleBindings and ClusterRoleBindings in the disposable lab for additive grants. Do not modify your normal cluster.
- **Timeout / 404:** These do not count as denials. Verify API reachability and fixture creation.
- The runner removes only namespaces it created, checks deletion, and deletes its temporary credentials. A failed cleanup fails the run. After an interruption, inspect the dedicated lab rather than deleting an existing namespace by name elsewhere.
