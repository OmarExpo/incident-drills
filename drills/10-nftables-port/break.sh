#!/usr/bin/env bash
# Drill 10: a hardening change tightens inbound ports. Run on your laptop.
HERE=$(cd "$(dirname "$0")" && pwd)
source "$HERE/../../scripts/lib.sh" "$@"
sed -i '/4317/d' drills/10-nftables-port/ansible/vars.yml
ship "harden collector: tighten inbound to ssh + https" "harden-collector"
