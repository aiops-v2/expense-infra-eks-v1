#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

cd "$REPO_ROOT/terraform"
alb_sg="$(terraform output -raw alb_security_group_id)"
for sg in "$(terraform output -raw node_security_group_id)" "$(terraform output -raw cluster_primary_security_group_id)"; do
  ids="$(aws ec2 describe-security-group-rules --filters "Name=group-id,Values=$sg" \
    --query "SecurityGroupRules[?!IsEgress && FromPort==\`3000\` && ReferencedGroupInfo.GroupId=='$alb_sg'].SecurityGroupRuleId" --output text)"
  for id in $ids; do
    say "Revoking $id (ALB -> $sg :3000)"
    aws ec2 revoke-security-group-ingress --group-id "$sg" --security-group-rule-ids "$id"
  done
done
echo "Within ~30 s the expense-grafana target group turns unhealthy (Request timed out)."
