#!/usr/bin/env bash
# Bring the whole stack up: state bucket -> VPC/EKS/ECR -> platform add-ons.
# Safe to re-run: every step is idempotent.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REGION="${AWS_REGION:-ap-south-1}"
APP_NS="pulse"
MON_NS="monitoring"

log()  { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
fail() { printf '\033[1;31mERROR: %s\033[0m\n' "$*" >&2; exit 1; }

check_prereqs() {
  log "Checking prerequisites"
  for bin in aws terraform kubectl helm; do
    command -v "$bin" >/dev/null || fail "$bin is not installed"
  done
  aws sts get-caller-identity --query Arn --output text >/dev/null \
    || fail "AWS credentials not configured (run: aws configure / aws sso login)"
  [[ -f "$ROOT/terraform/infra/terraform.tfvars" ]] \
    || fail "Create terraform/infra/terraform.tfvars from terraform.tfvars.example first"
}

state_bucket() {
  log "Ensuring Terraform state bucket exists"
  terraform -chdir="$ROOT/terraform/bootstrap" init -input=false >/dev/null
  terraform -chdir="$ROOT/terraform/bootstrap" apply -input=false -auto-approve -var "region=$REGION" >/dev/null
  STATE_BUCKET="$(terraform -chdir="$ROOT/terraform/bootstrap" output -raw state_bucket)"
  echo "State bucket: $STATE_BUCKET"
}

infra() {
  log "Applying VPC, EKS, ECR and GitHub OIDC (first run takes ~15 min)"
  terraform -chdir="$ROOT/terraform/infra" init -input=false -reconfigure \
    -backend-config="bucket=$STATE_BUCKET" -backend-config="region=$REGION" >/dev/null
  terraform -chdir="$ROOT/terraform/infra" apply -input=false -auto-approve -var "region=$REGION"
  CLUSTER="$(terraform -chdir="$ROOT/terraform/infra" output -raw cluster_name)"
  aws eks update-kubeconfig --region "$REGION" --name "$CLUSTER"
  kubectl wait --for=condition=Ready nodes --all --timeout=10m
}

platform() {
  log "Installing platform add-ons with Helm"
  helm repo add metrics-server https://kubernetes-sigs.github.io/metrics-server/ >/dev/null
  helm repo add prometheus-community https://prometheus-community.github.io/helm-charts >/dev/null
  helm repo add traefik https://traefik.github.io/charts >/dev/null
  helm repo update >/dev/null

  # metrics-server feeds CPU/memory to the HorizontalPodAutoscaler
  helm upgrade --install metrics-server metrics-server/metrics-server \
    -n kube-system --wait

  kubectl create namespace "$MON_NS" --dry-run=client -o yaml | kubectl apply -f -
  if ! kubectl -n "$MON_NS" get secret grafana-admin >/dev/null 2>&1; then
    kubectl -n "$MON_NS" create secret generic grafana-admin \
      --from-literal=admin-user=admin \
      --from-literal=admin-password="$(openssl rand -base64 18)"
  fi
  # Installed before Traefik so the ServiceMonitor CRD exists
  helm upgrade --install kube-prometheus-stack prometheus-community/kube-prometheus-stack \
    -n "$MON_NS" -f "$ROOT/platform/kube-prometheus-stack-values.yaml" --wait --timeout 10m

  helm upgrade --install traefik traefik/traefik \
    -n traefik --create-namespace -f "$ROOT/platform/traefik-values.yaml" --wait

  kubectl create namespace "$APP_NS" --dry-run=client -o yaml | kubectl apply -f -
}

summary() {
  local lb pw
  lb="$(kubectl -n traefik get svc traefik -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')"
  pw="$(kubectl -n "$MON_NS" get secret grafana-admin -o jsonpath='{.data.admin-password}' | base64 -d)"
  log "Done"
  cat <<SUMMARY
App URL (after first deploy):  http://$lb/
Grafana:   kubectl -n $MON_NS port-forward svc/kube-prometheus-stack-grafana 3000:80
           then open http://localhost:3000  (admin / $pw)
Prometheus: kubectl -n $MON_NS port-forward svc/kube-prometheus-stack-prometheus 9090

Set these GitHub repository variables (Settings > Secrets and variables > Actions > Variables):
  AWS_REGION        = $REGION
  AWS_ROLE_ARN      = $(terraform -chdir="$ROOT/terraform/infra" output -raw github_actions_role_arn)
  EKS_CLUSTER_NAME  = $(terraform -chdir="$ROOT/terraform/infra" output -raw cluster_name)
  DEPLOY_ENABLED    = true

Remember: run scripts/teardown.sh when you finish for the day.
SUMMARY
}

check_prereqs
state_bucket
infra
platform
summary
