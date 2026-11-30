#!/usr/bin/env bash
# Drill 12. The incident is a manual change: run portal-change.sh in Killercoda (README step 2).
# This script only exists for step 6: './break.sh --pr' opens the tempting WRONG fix as a PR.
if [ "${1:-}" != "--pr" ]; then
  echo "This drill's break is a change made OUTSIDE Git. In Killercoda run: bash drills/12-tf-drift/portal-change.sh"
  exit 0
fi
HERE=$(cd "$(dirname "$0")" && pwd)
source "$HERE/../../scripts/lib.sh" --pr
sed -i 's#\["198.51.100.10/32"\]#["0.0.0.0/0"]#' drills/12-tf-drift/tofu/terraform.tfvars
ship "network: match code to prod so the plan is clean" "match-prod-ssh"
