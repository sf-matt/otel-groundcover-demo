# Minimal EKS cluster for the groundcover demo

Terraform for the smallest cluster that exercises the whole story: CI/CD trace → deploy → running app → traces, logs and metrics in groundcover.

## What it creates

| Piece | Detail | Approx. cost |
|---|---|---|
| VPC | 2 public subnets, **no NAT gateway** | $0 |
| EKS | Control plane, k8s 1.31, public API locked to `api_access_cidr` | ~$73/mo |
| Nodes | 2 × `t3.medium`, AL2023 (kernel supports the eBPF sensor) | ~$60/mo |
| groundcover | Helm chart, sensor DaemonSet only; backend is groundcover SaaS | n/a |
| Argo CD | Helm chart, default values | n/a |

Destroy it after each demo and it costs a few dollars. Fargate is not used for workloads because the eBPF sensor is a DaemonSet (see [../fargate/](../fargate) for the OTLP-only path).

Public subnets with no NAT keep it cheap. Nodes have public IPs, but the node security group allows no inbound traffic from the internet. This is a demo layout, not a production one.

## Deploy

```bash
saml2aws login            # JumpCloud MFA push; one-time setup is in Notion: "AWS SE Account Setup"
export AWS_PROFILE=dev-se  # dev-se-playground account; region us-west-1

cd eks
cp terraform.tfvars.example terraform.tfvars   # gitignored; set groundcover_ingestion_key and api_access_cidr
terraform init
terraform apply                                # ~15 min

$(terraform output -raw kubeconfig_command)
kubectl apply -f ../argocd/application.yaml    # Argo CD now syncs k8s/ from main
```

The Argo CD Application is applied with `kubectl` rather than Terraform on purpose. Terraform can't plan a Kubernetes manifest before the cluster exists.

Credentials from `saml2aws` are short-lived. If `apply` fails with an auth error partway through, run `saml2aws login` again and re-run `terraform apply`.

## What to check

```bash
kubectl -n groundcover get pods          # one sensor pod per node
kubectl -n argocd get applications       # otel-groundcover-demo: Synced / Healthy
kubectl -n otel-groundcover-demo get pods,cronjob
```

[../k8s/traffic.yaml](../k8s/traffic.yaml) is a CronJob that calls `/work` and the `/fail/*` routes every minute, so traces, logs and metrics keep flowing without anyone calling the app.

In groundcover, filter by cluster `otel-gc-demo` (the `cluster_name` variable). Then:
1. Open the service map: traffic → `otel-groundcover-demo` → `orders` → `inventory`. Errors originate at `inventory` (~10% of requests).
2. Open an `app.startup` span. Its parent should be the CI/CD trace for the build that produced the running image.
3. Open an error trace from `/fail/exception` and jump to its log line via `trace_id`.

To refresh the link, push any change to `main`. CI builds, updates the image tag and `TRACEPARENT` in `k8s/deployment.yaml`, Argo CD syncs, and the new pod emits a fresh `app.startup` span.

## Notes and things to verify

- The `OTEL_EXPORTER_OTLP_ENDPOINT` in [../k8s/deployment.yaml](../k8s/deployment.yaml) targets `groundcover-sensor.groundcover.svc.cluster.local:4318`. Confirm that service name exists (`kubectl -n groundcover get svc`) after install and adjust if your chart version names it differently.
- The groundcover Helm value names in `main.tf` (`global.groundcover_token`, `clusterId`, `env`) follow groundcover's install docs as I know them. I haven't run this against a live account. If the release fails, check the current docs. Pin `groundcover_chart_version` and `argocd_chart_version` once it works.
- `terraform validate` passes. `terraform apply` has not been run.

## Tear down

```bash
kubectl delete -f ../argocd/application.yaml   # lets Argo CD clean up first
terraform destroy
```
