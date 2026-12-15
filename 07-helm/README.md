# Lesson 07 — Helm Package Management

Helm is the package manager for Kubernetes. This lesson bridges the manifest-driven workloads of Lessons 01–06 and reusable deployment automation.

Start with [the hands-on lab](LAB.md). It includes a self-contained chart, lifecycle tests, optional Cilium Ingress, debugging and cleanup. **The existing Lesson 06 web/API resources are not modified.**

## Learning objectives

- Understand Helm charts, templates, values, releases, namespaces, and revisions.
- Understand the difference between Helm's client-initiated operations and Kubernetes controllers' continuous reconciliation.
- Inspect a chart, lint and render it without installing anything.
- Install an application; verify Kubernetes Deployment, Pods, Service and connectivity.
- Upgrade configuration and replica count, inspect release history, and roll back.
- Enable an optional Cilium Ingress for a Helm-managed Service.
- Troubleshoot template errors, Kubernetes schema errors, deployment failures, and release drift.
- Clean up only the Helm demo release.

## Conceptual model

```text
Chart directory + values.yaml + CLI overrides
                    |
               Helm renderer
                    |
        Kubernetes manifest objects
                    |
                 API server
                    |
         Kubernetes controllers/kubelet
                    |
             Deployment and Pods
```

A *chart* is a reusable package of template files and defaults. A *release* is a particular installation of the chart into a cluster/namespace. Each successful upgrade or rollback records another revision. `values.yaml` contains defaults; `--set`, `--set-string`, and `-f` provide overrides that customize rendering.

Helm does not continuously watch and repair resources in the way that the Deployment controller watches replica counts. A Helm upgrade is an operation initiated by a user or automation. Kubernetes controllers subsequently keep the deployed Kubernetes resources aligned with their specifications.

## Main files

```text
07-helm/
├── README.md       # Concepts and objectives
├── LAB.md          # Reproducible steps and troubleshooting
└── helm/
    └── lesson07-echo/
        ├── Chart.yaml
        ├── values.yaml
        └── templates/
            ├── deployment.yaml
            ├── service.yaml
            └── ingress.yaml
```

The chart uses `hashicorp/http-echo` and a ClusterIP Service by default. Enabling the optional Ingress causes a dedicated Cilium NodePort front end to be created; the Helm chart itself only declares the Ingress resource and backing workload.

## Typical commands

| Action | Command |
|---|---|
| Validate chart structure | `helm lint CHART_PATH` |
| Preview manifests | `helm template RELEASE CHART_PATH` |
| Install | `helm install RELEASE CHART_PATH -n myk8s` |
| Inspect values | `helm get values RELEASE -n myk8s` |
| Upgrade | `helm upgrade RELEASE CHART_PATH -n myk8s -f overrides.yaml` |
| Revision history | `helm history RELEASE -n myk8s` |
| Roll back | `helm rollback RELEASE REVISION -n myk8s` |
| Remove a release | `helm uninstall RELEASE -n myk8s` |

Use `helm list -A` to inspect existing platform releases (for example Cilium), but do not change them in this lesson.

## Production considerations

Pin chart and image versions for reproducibility; inspect third-party chart templates before installation; use namespace-specific and least-privilege identities; treat chart values containing credentials as sensitive. Helm release metadata can contain rendered resources and values, so plain Helm values are not a secret store. Prefer Kubernetes Secret integrations or an appropriate external secret mechanism.

For team-managed releases, store chart source and values in Git and use deliberate change review. Helm provides upgrade history and rollback functionality, but it does not substitute for a backup of persistent application data.

## Official references

- [Helm documentation](https://helm.sh/docs/)
- [Chart template guide](https://helm.sh/docs/chart_template_guide/)
- [Helm commands](https://helm.sh/docs/helm/)
- [Kubernetes Deployments](https://kubernetes.io/docs/concepts/workloads/controllers/deployment/)
- [Cilium Ingress](https://docs.cilium.io/en/stable/network/servicemesh/ingress/)

[Hands-on Lab](LAB.md) · [Learning path](../README.md)
