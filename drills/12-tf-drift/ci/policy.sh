#!/usr/bin/env bash
# Drill 12 guard: SSH must never be open to the whole internet.
set -euo pipefail
f=drills/12-tf-drift/tofu/terraform.tfvars
if grep -Eq '"(0\.0\.0\.0/0|\*|::/0|Internet|Any)"' "$f"; then
  echo "::error file=$f,title=policy/no-open-ssh [12-tf-drift]::ssh_allowed_cidrs opens SSH to the whole internet. Restrict it to known ranges (VPN, bastion)."
  exit 1
fi
echo "OK [12-tf-drift]: SSH restricted to: $(grep -o '\[.*\]' "$f")"
