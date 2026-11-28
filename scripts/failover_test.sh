#!/usr/bin/env bash
# Stops one instance, watches the ALB take it out of rotation, then starts it again.
# Run availability_check.sh in another terminal at the same time.
#
#   ./scripts/failover_test.sh ha-web-web-1
set -euo pipefail

NAME="${1:?usage: $0 <instance Name tag, e.g. ha-web-web-1>}"
TG_NAME="${TG_NAME:-ha-web-tg}"

ID=$(aws ec2 describe-instances \
  --filters "Name=tag:Name,Values=$NAME" "Name=instance-state-name,Values=running" \
  --query 'Reservations[0].Instances[0].InstanceId' --output text)
[[ "$ID" == "None" ]] && { echo "no running instance called $NAME"; exit 1; }

TG_ARN=$(aws elbv2 describe-target-groups --names "$TG_NAME" \
  --query 'TargetGroups[0].TargetGroupArn' --output text)

target_health() {
  aws elbv2 describe-target-health --target-group-arn "$TG_ARN" \
    --query 'TargetHealthDescriptions[].[Target.Id,TargetHealth.State]' --output text
}

echo "before:"; target_health
echo
echo "stopping $NAME ($ID) at $(date +%T)"
aws ec2 stop-instances --instance-ids "$ID" >/dev/null

for _ in {1..12}; do
  sleep 10
  state=$(target_health | awk -v id="$ID" '$1==id {print $2}')
  echo "$(date +%T) $ID -> ${state:-gone}"
  [[ "$state" == "unused" || "$state" == "unhealthy" ]] && break
done

aws ec2 wait instance-stopped --instance-ids "$ID"
echo "stopped. starting it again..."
aws ec2 start-instances --instance-ids "$ID" >/dev/null
aws ec2 wait instance-running --instance-ids "$ID"

for _ in {1..30}; do
  sleep 10
  state=$(target_health | awk -v id="$ID" '$1==id {print $2}')
  echo "$(date +%T) $ID -> $state"
  [[ "$state" == "healthy" ]] && break
done

echo; echo "after:"; target_health
# note: the public IP changes after stop/start, re-run `terraform apply` to refresh the inventory
