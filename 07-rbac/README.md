# Lesson 07 — RBAC and Kubernetes Security

**Question:** Can the same workload identity read an app ConfigMap but not a Secret, write that ConfigMap, or read one in another namespace?

Authentication establishes *who* made the request. Kubernetes RBAC authorization checks the verb, API group, resource and scope. This lab uses a real, short-lived ServiceAccount token and calls the API rather than treating an admin's `kubectl auth can-i` or impersonation as proof of workload access.

| Object | Role in this lab |
|---|---|
| ServiceAccount | Namespaced identity `system:serviceaccount:lesson07-rbac:lesson07-reader` |
| Role | Grants only `get` and `list` on ConfigMaps in `lesson07-rbac` |
| RoleBinding | Connects the ServiceAccount to the Role in that namespace |
| ClusterRole | Reusable cluster-scoped definition; a RoleBinding can still scope applicable permissions to its own namespace |
| ClusterRoleBinding | Grants the referenced ClusterRole cluster-wide; not used here |

Permissions are additive: an omitted verb is not an explicit deny and another binding can grant it. The negative tests are assertions about the **effective** permissions on the test cluster, not merely the YAML. An HTTP 403 naming the test identity is different from an invalid token (401), a missing object (404), or an unreachable API. This lesson tests Kubernetes API authorization, not network access or a pod's filesystem.

**Predict before running:** The two ConfigMaps have the same name. Does that allow the same ServiceAccount to read both? What changes when only the Role exists but the RoleBinding does not?

Run [LAB.md](LAB.md) for the hands-on test, cleanup, and troubleshooting. See the [Kubernetes RBAC reference](https://kubernetes.io/docs/reference/access-authn-authz/rbac/).
