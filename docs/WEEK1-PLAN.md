# Week 1 plan: ship one app end to end

About 2 to 3 hours a day. The code is already scaffolded, so your job each day is to **understand it, run it, break it, and make it yours.** Typing it out or changing it yourself is what makes it hold up in interviews.

Rule for every day: **if you created AWS resources, run `make down` before you stop.**

---

## Day 0 (30 min): Setup
- [ ] Create a **public** GitHub repo `eks-app-delivery` and push this code
- [ ] Install the AWS CLI, Terraform ≥ 1.10, kubectl, Helm, jq and Docker (WSL2 on Windows works well)
- [ ] In AWS: create an IAM user or SSO login for yourself (not root) and **set a $10 AWS Budget alert**
- [ ] `aws sts get-caller-identity` works

## Day 1: Python app and Docker
- [ ] Read `app/main.py`. Why is the metric label the route template and not the raw URL?
- [ ] `make test`, `make run`, then hit `/`, `/api/items`, `/metrics`, `/chaos/error`
- [ ] `make build`, run the container, and confirm it runs as uid 10001 (`docker exec ... id`)
- [ ] **Make it yours:** add one endpoint of your own (e.g. `/api/items/{id}` DELETE) plus a test
- [ ] Push. The `app-ci-cd` workflow should run lint and tests (build/push is skipped until AWS is set up)

## Day 2: Terraform foundations
- [ ] Read `vpc.tf`. Draw the subnets, route tables and NAT gateway on paper
- [ ] Read `eks.tf` and `github-oidc.tf`. Be able to explain each IAM role in one sentence
- [ ] `make tf-check`
- [ ] Create `terraform.tfvars`, then `make up` (about 20 min). While it runs, read the `terraform plan` output
- [ ] `kubectl get nodes -o wide`: are the nodes in private subnets? Spot?
- [ ] `make down`

## Day 3: CI/CD
- [ ] `make up`, then add the 4 GitHub repository variables it prints
- [ ] Create a GitHub **environment** called `dev` (Settings > Environments). Optionally add yourself as a required reviewer
- [ ] Push a change to `app/` on main and watch build → scan → push → deploy
- [ ] Open the app through the load balancer URL
- [ ] **Break it on purpose:** change the readiness probe path to `/nope` and push. Watch Helm roll back automatically. Revert
- [ ] Open a PR to see that PRs run tests and scans but do not deploy
- [ ] `make down`

## Day 4: Kubernetes behaviour
- [ ] `make up`, deploy
- [ ] Delete a pod and watch it come back. Drain a node (`kubectl drain`) and watch the PDB keep one pod up
- [ ] Load test: `kubectl run load --image=busybox -- /bin/sh -c "while true; do wget -q -O- http://pulse-api.pulse.svc/; done"` (run 3 or 4), then `kubectl get hpa -w`
- [ ] Note in your own words: startup vs liveness vs readiness probes
- [ ] `make down`

## Day 5: Monitoring and alerts
- [ ] `make up`, deploy, port-forward Grafana (command printed by bootstrap)
- [ ] Find the **pulse-api / Service Overview** dashboard
- [ ] Run the error-rate demo from the README. Watch the alert go Pending → Firing in Prometheus (`/alerts`)
- [ ] Hit `/chaos/slow?seconds=1` in a loop and watch p95 latency and the latency alert
- [ ] **Stretch:** create a free Slack workspace, add an incoming webhook, and enable the Slack receiver
- [ ] **Take screenshots now** (dashboard, firing alert, Slack message, green pipeline)
- [ ] `make down`

## Day 6: Polish
- [ ] Add the screenshots to the README
- [ ] Re-read the "Design decisions" section and rewrite it in your own words
- [ ] Pin the repo on your GitHub profile
- [ ] Write a GitHub profile README (`<username>/<username>` repo): one-line intro, tech stack, and pinned projects

## Day 7: Share it
- [ ] Update your LinkedIn headline: *Platform / DevOps Engineer | Kubernetes · AWS · Terraform · CI/CD · Observability*
- [ ] Post on LinkedIn (draft below) with the architecture diagram or the Grafana screenshot
- [ ] Add the repo to the Featured section of your LinkedIn profile

---

## LinkedIn post draft

> I built and open-sourced a small but complete delivery platform on AWS this week 🚀
>
> One FastAPI service, shipped end to end:
> 🏗️ Terraform: VPC, EKS (Spot nodes), ECR, written without community modules so every IAM decision is explicit
> 🔐 GitHub Actions → AWS via OIDC, with no stored access keys. The CI role can only deploy to one namespace.
> 🛡️ Trivy blocks images with fixable HIGH/CRITICAL CVEs
> ☸️ Helm: probes, HPA, PodDisruptionBudget, non-root read-only containers, auto-rollback on failed deploys
> 📈 Prometheus + Grafana: RED metrics, error-rate and latency alerts I can trigger on demand with chaos endpoints
> 💸 One command up, one down. A 3-hour session costs about ₹55.
>
> The part I enjoyed most: [your real learning, e.g. why the NLB has to be deleted before terraform destroy]
>
> Repo: github.com/<you>/eks-app-delivery
> Next up: an internal developer platform with Backstage and Argo CD.
>
> #DevOps #Kubernetes #AWS #Terraform #PlatformEngineering #SRE

---

## Interview questions this project prepares you for
1. Walk me through what happens from `git push` to the pod serving traffic.
2. How does GitHub Actions get AWS access without keys? What stops another repo from using your role?
3. Why did the deploy roll back when readiness failed? What's the difference between the three probe types?
4. Why might `terraform destroy` hang on the VPC, and how did you fix it?
5. How did you decide the alert thresholds? What's wrong with alerting on CPU?
6. Why Spot nodes, and what protects the app when a Spot node is reclaimed?
7. How would you make this production-ready? (multi-AZ NAT, TLS, GitOps, persistent metrics, SLOs)
