# Lesson 07 — Helm: package, install, upgrade, rollback, and troubleshoot

This standalone lesson follows Lesson 06 and precedes RBAC. **It does not change existing `lesson06-web`, `lesson06-api`, or `lesson06-web` Ingress objects.** It deploys a separate application using the local chart in [`helm/lesson07-echo`](helm/lesson07-echo/).

## Learning objectives

Understand chart vs release vs revision; `Chart.yaml`, `values.yaml`, and Go template rendering; declarative configuration; install/upgrade/rollback/uninstall; release history; chart linting, dry runs, and optional Ingress integration.

Helm is a Kubernetes package manager, **not** a Kubernetes controller that continuously reconciles Helm releases. Helm renders manifests, submits them to the API, and stores release state in the cluster. Kubernetes controllers then reconcile the resulting Kubernetes resources. An ordinary `kubectl edit` of a Helm-managed resource is not automatically reverted just because Helm exists.

| Term | Meaning | In this exercise |
|---|---|---|
| Chart | Reusable package of templates and defaults | `helm/lesson07-echo` |
| Values | User-selected inputs to chart templates | `message`, `replicaCount`, `ingress.enabled` |
| Release | Installed instance of a chart in a namespace | `lesson07-helm-demo` in `myk8s` |
| Revision | Numbered recorded release operation | Initial install revision 1; upgrades and rollbacks create later revisions |
| Repository / OCI registry | Distribution location for charts | Not needed: this exercise uses a local chart |

## Prerequisites

Run from the repository root on the Ubuntu lab host; verify the correct kind context and namespace.

```bash
cd ~/kubernetes-learning-lab
kubectl config current-context
kubectl get nodes
kubectl get ns myk8s
helm version --short
helm list -n myk8s
```

The Lesson 00 bootstrap installs Helm. This exercise uses its installed version (Helm 3 or Helm 4); some command flags differ across major versions. Use `helm <command> --help` when adapting options. **Do not run Helm upgrades against the Cilium or storage releases in this exercise.**

## 07-1 — Inspect and render a chart before installing

```bash
CHART=07-helm/helm/lesson07-echo
RELEASE=lesson07-helm-demo
NS=myk8s

find "$CHART" -type f | sort
cat "$CHART/Chart.yaml"
cat "$CHART/values.yaml"
helm lint "$CHART"
helm template "$RELEASE" "$CHART" --namespace "$NS" > /tmp/lesson07-helm-rendered.yaml
grep -E '^(kind:|  name:)' /tmp/lesson07-helm-rendered.yaml
```

Expected: lint passes and the rendered output includes one Deployment and one ClusterIP Service. No Kubernetes resources have been created yet. Use `helm template ... --set message="..." ` to preview overrides without installing.

## 07-2 — Install and test the release

Check that the chosen release name is unused, then install:

```bash
helm status "$RELEASE" -n "$NS" || true
helm install "$RELEASE" "$CHART" -n "$NS" --wait --timeout 3m
kubectl get deploy,svc,pod -n "$NS" -l app.kubernetes.io/instance="$RELEASE"
helm status "$RELEASE" -n "$NS"
helm get values "$RELEASE" -n "$NS"
helm get manifest "$RELEASE" -n "$NS" | head -n 35
```

For a portable connectivity check, use a short-lived port-forward from the Ubuntu host:

```bash
kubectl port-forward -n "$NS" "svc/$RELEASE" 18086:5678 > /tmp/lesson07-helm-portforward.log 2>&1 &
PF_PID=$!
sleep 3
curl -fsS http://127.0.0.1:18086/
kill "$PF_PID"
wait "$PF_PID" 2>/dev/null || true
```

Expected: `Hello from Helm v1`. The Service stays ClusterIP; port-forward is only a temporary debugging connection.

## 07-3 — Upgrade values and inspect release history

```bash
helm upgrade "$RELEASE" "$CHART" -n "$NS" \
  --set-string message="Hello from Helm v2" \
  --set replicaCount=2 --wait --timeout 3m

helm history "$RELEASE" -n "$NS"
kubectl rollout status -n "$NS" "deployment/$RELEASE" --timeout=120s
kubectl get pods -n "$NS" -l app.kubernetes.io/instance="$RELEASE"
helm get values "$RELEASE" -n "$NS"
```

Expected: two ready replicas, release revision 2, and `message` now set to v2. To test the response, repeat the Step 2 port-forward commands; expected response is `Hello from Helm v2`.

**Why `--set-string`?** It explicitly keeps the message a string. A values file (`-f values-override.yaml`) is preferable for repeatable multi-setting configuration. Chart defaults live in `values.yaml`; user overrides live in the Helm release.

## 07-4 — Roll back and verify

```bash
helm rollback "$RELEASE" 1 -n "$NS" --wait --timeout 3m
helm history "$RELEASE" -n "$NS"
helm get values "$RELEASE" -n "$NS"
kubectl get pods -n "$NS" -l app.kubernetes.io/instance="$RELEASE"
```

Expected: configuration returns to v1 and one replica. **Rollback creates another revision**; it does not erase revision 2. Repeat the port-forward test to verify the v1 response.

## 07-5 — Optional: expose the Helm release through Cilium Ingress

This enables a *new*, dedicated Ingress for `helm.myk8s.local`. It does not modify the existing Lesson 06 Ingress.

```bash
helm upgrade "$RELEASE" "$CHART" -n "$NS" \
  --set ingress.enabled=true --wait --timeout 3m
kubectl get ingress,svc -n "$NS"
HELM_INGRESS_PORT=$(kubectl get svc "cilium-ingress-$RELEASE" -n "$NS" \
  -o jsonpath='{.spec.ports[?(@.port==80)].nodePort}')
NODE_IP=$(docker inspect -f '{{(index .NetworkSettings.Networks "kind").IPAddress}}' kind-worker)
printf 'Node: %s, Helm Ingress HTTP port: %s\n' "$NODE_IP" "$HELM_INGRESS_PORT"
curl -sS --max-time 10 -H 'Host: helm.myk8s.local' \
  "http://${NODE_IP}:${HELM_INGRESS_PORT}/"
```

Expected: v1 message and HTTP 200, after Cilium converges. If the Ingress Service name differs on your version, inspect the generated Services before setting the port.

## 07-6 — Troubleshooting and intentionally invalid values

**Do not apply malformed deployments to the working lab.** First experiment locally with rendering/linting:

```bash
helm template "$RELEASE" "$CHART" -n "$NS" --set replicaCount=not-a-number \
  > /tmp/lesson07-helm-bad.yaml
```

Rendering may succeed because templates are text generation, while Kubernetes schema validation would reject the rendered integer field. Inspect the output and compare:

```bash
grep -A 4 '^spec:' /tmp/lesson07-helm-bad.yaml | head
kubectl apply --dry-run=server -f /tmp/lesson07-helm-bad.yaml
```

The final command performs server-side validation without persisting resources. It may report Helm ownership conflicts on **existing** managed objects when their names overlap; the key point is to inspect the schema/error details rather than applying invalid YAML.

Useful diagnostics:

```bash
helm lint "$CHART"
helm template "$RELEASE" "$CHART" -n "$NS"
helm status "$RELEASE" -n "$NS"
helm history "$RELEASE" -n "$NS"
helm get manifest "$RELEASE" -n "$NS"
kubectl describe deploy "$RELEASE" -n "$NS"
kubectl get events -n "$NS" --sort-by=.lastTimestamp | tail -n 20
```

A chart may render successfully but still fail cluster API validation or workload readiness checks. Separate **template generation**, **Kubernetes object acceptance**, and **actual application behavior** when troubleshooting.

## 07-7 — Cleanup / required end state

```bash
helm uninstall "$RELEASE" -n "$NS"
kubectl get deploy,svc,ingress -n "$NS" | grep "$RELEASE" || true
```

`helm uninstall` deletes only the resources owned by this demo release. It does not delete the `myk8s` namespace, core Cilium release, or existing Lesson 06 web/API workloads. Keep the earlier Lesson 06 resources only if you want to reuse them in later network-policy labs.

## Reference documentation

- [Helm chart template guide](https://helm.sh/docs/chart_template_guide/)
- [Using Helm: install, upgrade, rollback, values](https://helm.sh/docs/intro/using_helm/)
- [Helm command reference](https://helm.sh/docs/helm/)
- [Cilium Ingress](https://docs.cilium.io/en/stable/network/servicemesh/ingress/)

[Theory notes](README.md) · [Previous: Lesson 06 Ingress](../06-ingress-external-access/LAB.md) · [Learning path](../README.md)
