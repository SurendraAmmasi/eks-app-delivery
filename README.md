# eks-app-delivery

**One small app, shipped end to end the way a product team would run it:** infrastructure as code, a secure CI/CD pipeline, Kubernetes with autoscaling, and monitoring with real alerts.

![Terraform](https://img.shields.io/badge/Terraform-7B42BC?logo=terraform&logoColor=white)
![AWS EKS](https://img.shields.io/badge/AWS%20EKS-FF9900?logo=amazoneks&logoColor=white)
![Kubernetes](https://img.shields.io/badge/Kubernetes-326CE5?logo=kubernetes&logoColor=white)
![GitHub Actions](https://img.shields.io/badge/GitHub%20Actions-2088FF?logo=githubactions&logoColor=white)
![Prometheus](https://img.shields.io/badge/Prometheus-E6522C?logo=prometheus&logoColor=white)
![Grafana](https://img.shields.io/badge/Grafana-F46800?logo=grafana&logoColor=white)
![Python](https://img.shields.io/badge/Python-3776AB?logo=python&logoColor=white)

> 📸 _Add screenshots here once it runs: the Grafana dashboard, a firing alert, and a green pipeline._

## Architecture

```mermaid
flowchart LR
  dev([Developer]) -->|git push| gh[GitHub]
  subgraph CI["GitHub Actions"]
    t[ruff + pytest] --> b[docker build] --> s[Trivy scan] --> p[push to ECR] --> d[helm upgrade]
  end
  gh --> CI
  CI -. OIDC, no stored keys .-> iam[IAM role]
  p --> ecr[(Amazon ECR)]

  subgraph AWS["AWS ap-south-1 (Terraform)"]
    subgraph VPC["VPC: 2 public + 2 private subnets"]
      nlb[Network Load Balancer] --> traefik[Traefik ingress]
      subgraph EKS["EKS, Spot node group"]
        traefik --> svc[pulse-api Service] --> pods[pulse-api pods<br/>HPA 2 to 6]
        prom[Prometheus] -->|scrape /metrics| pods
        prom --> am[Alertmanager]
        graf[Grafana] --> prom
      end
    end
  end
  d --> EKS
  user([User]) --> nlb
  am -.-> slack([Slack])
```

## What's in here

| Area | What it does | Where |
| --- | --- | --- |
| **Python** | FastAPI service with health probes, Prometheus metrics (RED: rate, errors, duration) and chaos endpoints to trigger alerts on demand | [`app/`](app) |
| **Terraform** | VPC, EKS, managed Spot node group, ECR, IRSA, and a GitHub OIDC role. Plain resources, no community modules, so every IAM decision is visible. Remote state in S3 with native locking | [`terraform/`](terraform) |
| **CI/CD** | Lint, test, build, Trivy scan, push to ECR, Helm deploy with automatic rollback and smoke test. AWS access through OIDC, so no access keys are stored | [`.github/workflows/`](.github/workflows) |
| **Kubernetes** | Helm chart with startup, liveness and readiness probes, HPA, PodDisruptionBudget, topology spread, non-root read-only container | [`helm/pulse-api/`](helm/pulse-api) |
| **Monitoring** | kube-prometheus-stack, a ServiceMonitor, three alert rules (error rate, p95 latency, restarts), and a Grafana dashboard shipped with the app | [`platform/`](platform), [`helm/pulse-api/`](helm/pulse-api) |
| **Bash** | One command up, one command down. Idempotent, with prerequisite checks and safe ordering on teardown | [`scripts/`](scripts) |

## Quick start

**Prerequisites:** AWS account and CLI, Terraform ≥ 1.10, kubectl, Helm, jq, Docker.

```bash
# 1. Configure
cp terraform/infra/terraform.tfvars.example terraform/infra/terraform.tfvars
#    set github_repository = "<your-user>/eks-app-delivery"

# 2. Create everything (~15-20 min the first time)
make up

# 3. Copy the GitHub variables the script prints into
#    Settings > Secrets and variables > Actions > Variables, then push to main.

# 4. Destroy when you're done for the day
make down
```

Run locally without AWS:

```bash
cd app && pip install -r requirements-dev.txt && pytest -q && uvicorn main:app --reload
curl localhost:8000/metrics
```

## Demo: trigger an alert

```bash
LB=$(kubectl -n traefik get svc traefik -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')

# Make about 30% of requests fail for 6 minutes -> PulseApiHighErrorRate fires
for i in $(seq 1 2000); do curl -s "http://$LB/chaos/error?rate=0.3" >/dev/null; sleep 0.2; done

# Generate CPU load -> watch the HPA add pods
kubectl -n pulse get hpa -w
```

## Design decisions

- **Plain Terraform resources instead of the community EKS module.** More lines, but I can explain every IAM role and access entry, and that's the point of this repo.
- **EKS access entries, not the `aws-auth` ConfigMap.** The CI role only gets `AmazonEKSEditPolicy` scoped to the `pulse` namespace, not cluster admin.
- **GitHub OIDC instead of access keys.** The IAM role trusts only `main` of this one repo.
- **Spot nodes, one NAT gateway, no persistent volumes.** This is a demo cluster built to be destroyed nightly. Production would use one NAT per AZ, a mix of on-demand and Spot, and persistent Prometheus storage.
- **No CPU limit on the container.** It avoids CFS throttling. The memory limit stays, and the HPA handles CPU pressure.
- **The metric `path` label uses the route template** (`/api/items/{item_id}`), keeping Prometheus cardinality bounded. There's a unit test for it.
- **Immutable image tags (git SHA) in ECR**, so every deploy is traceable to a commit.

## Cost

Region `ap-south-1`, approximate on-demand pricing:

| Resource | ~USD / hour |
| --- | --- |
| EKS control plane | 0.10 |
| NAT gateway | 0.06 |
| 2 × t3.medium Spot | 0.03 |
| Network Load Balancer | 0.02 |
| **Total** | **~0.21 (≈ ₹18/hour)** |

A 3-hour session costs about ₹55. Left running all day, it's about ₹430. **Always run `make down`.** Set an [AWS Budget](https://docs.aws.amazon.com/cost-management/latest/userguide/budgets-create.html) alert at $10 as a safety net.

## What I'd do next

- TLS with cert-manager and a real domain via Route 53
- GitOps with Argo CD instead of `helm upgrade` from CI
- SLOs and error budgets, and k6 load tests in the pipeline
- Karpenter for node autoscaling
- test this

## License

MIT
