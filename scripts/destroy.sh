#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

read -r -p "This deletes the ALB, instances, VPC and DNS record. Type 'yes' to continue: " answer
[[ "$answer" == "yes" ]] || { echo "aborted"; exit 1; }

terraform -chdir="$ROOT/terraform" destroy -auto-approve
rm -f "$ROOT/ansible/inventory/hosts.ini"
