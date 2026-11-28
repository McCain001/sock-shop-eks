#!/usr/bin/env bash
# Build the infra with terraform, then configure the servers with ansible.
#   ./scripts/deploy.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TF_DIR="$ROOT/terraform"
ANSIBLE_DIR="$ROOT/ansible"

log() { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }

for cmd in terraform ansible-playbook aws; do
  command -v "$cmd" >/dev/null || { echo "missing: $cmd"; exit 1; }
done

if [[ ! -f "$TF_DIR/terraform.tfvars" ]]; then
  echo "copy terraform/terraform.tfvars.example to terraform/terraform.tfvars and fill it in first"
  exit 1
fi

log "terraform apply"
terraform -chdir="$TF_DIR" init -input=false
terraform -chdir="$TF_DIR" apply -input=false -auto-approve

log "waiting for SSH on all instances"
for ip in $(terraform -chdir="$TF_DIR" output -json web_public_ips | jq -r '.[]'); do
  printf '  %s ' "$ip"
  for _ in {1..30}; do
    if nc -z -w 3 "$ip" 22 2>/dev/null; then echo "up"; break; fi
    printf '.'; sleep 5
  done
done

log "ansible"
cd "$ANSIBLE_DIR"
ansible-galaxy collection install -r requirements.yml >/dev/null
ansible-playbook site.yml

URL="$(terraform -chdir="$TF_DIR" output -raw site_url)"
log "checking $URL"
for _ in {1..20}; do
  if curl -fsS -o /dev/null "$URL/health"; then
    echo "site is up: $URL"
    exit 0
  fi
  sleep 5   # targets need 2 healthy checks (20s) before the ALB sends traffic
done
echo "site didn't come up, check target health:"
echo "  aws elbv2 describe-target-health --target-group-arn \$(aws elbv2 describe-target-groups --names ha-web-tg --query 'TargetGroups[0].TargetGroupArn' --output text)"
exit 1
