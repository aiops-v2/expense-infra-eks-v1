#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

say "terraform apply recreates the two missing rules (plan first, review, then apply)"
cd "$REPO_ROOT/terraform"
terraform plan -target=aws_vpc_security_group_ingress_rule.nodes_from_alb
terraform apply -target=aws_vpc_security_group_ingress_rule.nodes_from_alb
