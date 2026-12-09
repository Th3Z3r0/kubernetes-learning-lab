# Lesson 07 progress

## 1. Baseline (2026-12-09)
- Base: `ed8bd08` (main, Lesson 06 complete); clean checkout; branch `lesson/07-rbac` in an isolated clone.
- Read the root learning path, lesson layout, and existing Lesson 00 validator. `bash -n` passed on its three existing scripts.
- Ran `bash 00-prerequisites/scripts/lab-manager.sh check --no-smoke` **before edits** with an empty, isolated kubeconfig: exit 1 (5 passed, 9 failed). This host has no kind/Docker/Helm or reference lab. No repair, bootstrap, or connection to an existing cluster was attempted. Treat the reference baseline as unverified, not as a regression. Prepare isolated API-only evidence separately.

## 2. Implementation
- Added concept notes, a hands-on runbook, synthetic fixtures, a least-privilege Role and RoleBinding, and an executable-through-Bash acceptance runner.
- The runner uses an isolated kubeconfig and a real short-lived test token. It checks the returned fixture and the HTTP 403 reason, identity, verb, resource and namespace. No credential is logged.
- Updated only the Lesson 07 links in the root README. Lesson 06 files remain unchanged.

## 3. Verification
- Executed the runner twice against a fresh loopback-only Kubernetes v1.35.0 control plane (kubectl v1.35.0, etcd 3.6.6, namespace controller), with no nodes or workloads. No existing cluster or production context was used.
- Each run passed both allowed requests (get and list a ConfigMap) and four expected HTTP 403 requests (before binding, Secret read, cross-namespace ConfigMap read, and ConfigMap patch with server-side dry run).
- Both runs verified fixture namespaces were deleted; the second run proved the test could start fresh again. The control plane was then stopped and temporary credentials and data removed.
- Safety checks passed for missing kubeconfig, non-lab context name and non-loopback server. Bash syntax, patch whitespace, and zero changes under `06-ingress-external-access/` were verified.
- The full reference kind/Cilium/storage baseline remains unverified in this environment. No push or merge. The local branch, patch and test output accompany the handoff.
