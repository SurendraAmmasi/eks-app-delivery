#!/usr/bin/env bash
# Tear everything down except the state bucket, to stop paying for EKS,
# NAT gateway, EC2 and the load balancer.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REGION="${AWS_REGION:-ap-south-1}"

log() { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }

STATE_BUCKET="$(terraform -chdir="$ROOT/terraform/bootstrap" output -raw state_bucket)"
terraform -chdir="$ROOT/terraform/infra" init -input=false -reconfigure \
  -backend-config="bucket=$STATE_BUCKET" -backend-config="region=$REGION" >/dev/null

if kubectl cluster-info >/dev/null 2>&1; then
  # The NLB is created by Kubernetes, not Terraform. If it isn't deleted
  # first, it holds ENIs in the subnets and 'terraform destroy' hangs on the VPC.
  log "Deleting Kubernetes-managed load balancers"
  helm uninstall traefik -n traefik --wait 2>/dev/null || true
  kubectl get svc -A -o json \
    | jq -r '.items[] | select(.spec.type=="LoadBalancer") | "\(.metadata.namespace) \(.metadata.name)"' \
    | while read -r ns name; do kubectl -n "$ns" delete svc "$name" --wait; done

  log "Waiting 60s for AWS to release load balancer network interfaces"
  sleep 60
fi

log "Destroying VPC, EKS, ECR and IAM (takes ~10 min)"
terraform -chdir="$ROOT/terraform/infra" destroy -input=false -auto-approve -var "region=$REGION"

log "Teardown complete. The state bucket $STATE_BUCKET is kept (costs ~nothing)."
