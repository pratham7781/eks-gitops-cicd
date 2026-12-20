<!--
README.md - TEMPLATE for your GitHub repo. Replace every [FILL IN ...] after
you finish the project, and drop your screenshots into docs/screenshots/ using
the exact file names below so the images show up automatically.
-->

# CI/CD Pipeline with Docker, Amazon EKS and GitOps (Argo CD)

![app-ci-cd](https://github.com/pratham7781/eks-gitops-cicd/actions/workflows/ci.yml/badge.svg)
![terraform-ci](https://github.com/pratham7781/eks-gitops-cicd/actions/workflows/terraform-ci.yml/badge.svg)

A production-style delivery pipeline: every push to `main` is linted, tested, built into a
non-root container image, scanned with Trivy, pushed to Amazon ECR (authenticated with GitHub
OIDC, no stored AWS keys), and deployed to Amazon EKS by Argo CD using GitOps. Rollback is a
`git revert`; manual drift in the cluster is automatically corrected.

## Architecture

```mermaid
flowchart LR
  dev[Developer] -->|git push| repo[GitHub repo]
  repo --> ci[GitHub Actions]
  ci -->|lint, test, build, Trivy| ci
  ci -->|OIDC AssumeRole| iam[IAM role]
  ci -->|push image tagged with git SHA| ecr[(Amazon ECR)]
  ci -->|commit new tag to values-dev.yaml| repo
  subgraph EKS[Amazon EKS - private subnets]
    argo[Argo CD] -->|helm render + apply| app[Flask pods + HPA]
    lbc[AWS Load Balancer Controller]
    ms[metrics-server] --> app
  end
  argo -->|polls every 60s| repo
  app -->|pull image| ecr
  user[User] --> alb[Application Load Balancer]
  lbc -->|creates from Ingress| alb
  alb --> app
```

| Layer | Tool | What it does |
|---|---|---|
| App | Python Flask + gunicorn | `/`, `/health`, `/version` endpoints, 4 unit tests |
| Container | Docker multi-stage | Non-root user (UID 10001), read-only root FS in K8s |
| Registry | Amazon ECR | Immutable tags (git SHA), scan on push, lifecycle policy |
| Infra as Code | Terraform (official `vpc` v6, `eks` v21, `eks-pod-identity` modules) | VPC (2 AZs), EKS, managed node group 2x t3.medium |
| Packaging | Helm | Deployment (probes, limits, security context), Service, Ingress, HPA |
| Ingress | AWS Load Balancer Controller + Pod Identity | Ingress -> internet-facing ALB, IP targets |
| CI | GitHub Actions + OIDC | ruff, pytest, helm lint, Trivy (fail on CRITICAL), push, tag bump |
| CD | Argo CD | Auto-sync, prune, self-heal |
| State | S3 backend, native lockfile | Two state keys: `project2/bootstrap`, `project2/eks` |

### Repository structure
```
app/            Flask app, tests, Dockerfile
terraform/      bootstrap/ (ECR + GitHub OIDC role, kept)  eks/ (VPC + EKS, created per session)
helm/flask-app/ Helm chart + values-dev.yaml (CI updates the image tag here)
k8s-addons/     Helm values for AWS Load Balancer Controller and metrics-server
argocd/         Argo CD Helm values + Application manifest
scripts/        install-addons, install-argocd, destroy, check-leftovers
.github/        app-ci-cd and terraform-ci workflows
```

## How the pipeline works
1. Developer pushes a change under `app/`.
2. **lint-and-test**: ruff, pytest, helm lint.
3. **build-scan-push**: assumes an IAM role via OIDC (only `repo:pratham7781/eks-gitops-cicd:ref:refs/heads/main` is trusted), builds the image, Trivy scan fails the job on fixable CRITICAL CVEs, pushes `flask-gitops-app:<short-sha>`.
4. **update-helm-values**: commits the new tag to `helm/flask-app/values-dev.yaml`.
5. Argo CD detects the commit and performs a zero-downtime rolling update (`maxUnavailable: 0`, readiness probe gate).

## Key design decisions
- **GitOps pull model**: CI never has cluster credentials. Git is the single source of truth.
- **OIDC instead of access keys**: short-lived credentials, scoped to one repo + branch, ECR-only permissions.
- **AWS Load Balancer Controller instead of ingress-nginx**: the community ingress-nginx project was retired in March 2026 (no more security patches).
- **Supply-chain hardening**: Trivy action pinned to a known-safe version/commit SHA after the March 2026 trivy-action tag-poisoning incident (CVE-2026-33634).
- **Two Terraform stacks**: cheap, long-lived resources (ECR, IAM) are separate from the expensive cluster, which is created and destroyed each session.
- **HPA owns replicas**: the Deployment omits `replicas` when autoscaling is on, so Argo CD and the HPA never fight.

## Testing evidence

| # | Test | Result | Evidence |
|---|---|---|---|
| 1 | Container runs as non-root | `uid=10001(appuser)` | ![](docs/screenshots/02-container-nonroot.png) |
| 2 | CI pipeline green (lint, test, scan, push, tag bump) | [FILL IN run time] | ![](docs/screenshots/03-github-actions-green.png) |
| 3 | Trivy gate | 0 fixable CRITICAL | ![](docs/screenshots/04-trivy-scan-log.png) |
| 4 | Images tagged with git SHA in ECR | [FILL IN tags] | ![](docs/screenshots/05-ecr-images-sha-tags.png) |
| 5 | EKS cluster + 2 nodes Ready | [FILL IN version] | ![](docs/screenshots/08-kubectl-nodes-pods.png) |
| 6 | App reachable through ALB | `/health` -> 200 | ![](docs/screenshots/10-app-in-browser.png) |
| 7 | Argo CD Synced + Healthy | | ![](docs/screenshots/11-argocd-synced-healthy.png) |
| 8 | Code change auto-deployed (v1 -> v2) | [FILL IN minutes from push to live] | ![](docs/screenshots/13-gitops-auto-deploy-v2.png) |
| 9 | Rollback with `git revert` | back to v1 in [FILL IN] | ![](docs/screenshots/14-rollback-git-revert.png) |
| 10 | Self-heal after `kubectl delete deployment` | recreated in [FILL IN] s | ![](docs/screenshots/15-self-heal.png) |
| 11 | HPA scaled under load | 2 -> [FILL IN] pods | ![](docs/screenshots/16-hpa-scaling.png) |
| 12 | Clean destroy, no leftovers | | ![](docs/screenshots/18-destroy-clean.png) |

## Cost (ap-south-1, approximate, on-demand)

| Resource | Approx. hourly |
|---|---|
| EKS control plane | $0.10 |
| 2 x t3.medium nodes | ~$0.09 |
| NAT Gateway (+ data) | ~$0.06 |
| Application Load Balancer | ~$0.03 |
| Public IPv4, EBS, CloudWatch logs | ~$0.03 |
| **Total while running** | **~$0.30/hr (~$7/day)** |

Total spent building this project: **[FILL IN]**. The cluster was created only for working
sessions and destroyed afterwards with `scripts/destroy.sh` (Ingress/ALB first, then
`terraform destroy`). ECR + IAM (bootstrap stack) cost a few cents per month.

## Run it yourself
```bash
# 1. Bootstrap (once): ECR + GitHub OIDC role
cd terraform/bootstrap && terraform init && terraform apply
# 2. Add repo variable AWS_ROLE_ARN in GitHub (Settings > Secrets and variables > Actions > Variables)
# 3. Cluster (per session)
cd ../eks && terraform init && terraform apply
aws eks update-kubeconfig --region ap-south-1 --name eks-gitops-dev
cd ../.. && bash scripts/install-addons.sh && bash scripts/install-argocd.sh
# 4. Tear down
bash scripts/destroy.sh
```

## Lessons learned
- [FILL IN: e.g. why the ALB must be deleted before terraform destroy]
- [FILL IN: e.g. a CI error you hit and how you fixed it]

## Future improvements
- Staging/prod environments with Argo CD ApplicationSets and promotion via PR
- Image signing (cosign) and admission policy (Kyverno)
- HTTPS with ACM certificate + Route 53 domain on the ALB
- Karpenter for node autoscaling; Prometheus + Grafana for monitoring

---
Built by [FILL IN your name] - pdagrawal48@gmail.com - [LinkedIn URL]
